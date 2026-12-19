# Reports from one device, oldest first: each point goes to the run the bus was on at that time (Trace, Replay, Trip
# History), and the newest becomes the bus's last report (an older one arriving late does not overwrite it). One query
# for the runs and one insert for the points, however many points come at once (the Driver app sends batches).
#   points: [{ at, lat, lng, speed_kmh, heading, battery_pct, gps_signal, gsm_bars, accuracy_m, approximate, mock, acc, alarm_type }]
#   (accuracy_m / approximate / mock from the phone; acc = ignition on, alarm_type from a tracker)
# The last report also stores its device status (LiveMap::DeviceStatus, V5-D2) and source (phone / tracker). A tracker wins: a
# phone's point does not replace a tracker's report less than LiveMap::OFFLINE_AFTER older. A 0,0 point (a tracker with no fix)
# is not added to the run and does not move the bus: its last report keeps the previous place and shows Weak GPS.
# run: the run to add the points to when the caller knows it (the Driver app's trip on the road), else the bus's run then.
# Each run's newest point goes out on the WebSocket to the screens that show that bus (Realtime.positions).
# Returns { recorded:, runs: [runs the points went to] }.
module Telematics
  class Ingest < ApplicationService
    FIELDS = %i[lat lng speed_kmh heading battery_pct gps_signal gsm_bars accuracy_m acc].freeze
    NEWER = "vehicle_live_positions.recorded_at <= EXCLUDED.recorded_at".freeze
    # A phone's point replaces a tracker's report only when the tracker has gone quiet.
    TRACKER_WINS = "(EXCLUDED.source = 'tracker' OR vehicle_live_positions.source = 'phone' OR " \
                   "vehicle_live_positions.recorded_at <= EXCLUDED.recorded_at - interval '#{LiveMap::OFFLINE_AFTER.to_i} seconds')".freeze

    def initialize(device:, points:, run: nil)
      @device = device
      @points = points.map { it.to_h.symbolize_keys }.sort_by { it[:at] }
      @run = run
    end

    def call
      vehicle = @device.vehicle or raise Error, "This device is not fitted to a bus"
      raise Error, "A ping needs a position" if @points.any? { it[:lat].nil? || it[:lng].nil? }
      return { recorded: 0, runs: [] } if @points.empty?

      runs = @run ? [ @run ] : runs_of(vehicle)
      placed = @points.map { [ it, @run || LiveMap.run_now(runs, it[:at]) ] }
      on_runs = placed.select { |p, run| run && !LiveMap::DeviceStatus.no_fix?(p) }
      add_to_runs(on_runs)
      save_last(vehicle, *placed.last)
      Realtime.positions(on_runs.group_by(&:last).transform_values { it.last.first })
      { recorded: @points.size, runs: placed.filter_map(&:last).uniq }
    end

    private

    def runs_of(vehicle)
      days = (@points.first[:at].to_date - 1)..@points.last[:at].to_date
      TripOccurrence.where(vehicle:, date: days).where.not(status: LiveMap::NOT_DRIVEN).to_a
    end

    def add_to_runs(placed)
      return if placed.empty?

      dates = placed.map { it.last.date }
      Occurrences::Partitions.ensure!(dates.min, dates.max)
      OccurrencePosition.insert_all!(placed.map do |p, run|
        { occurrence_id: run.id, occurrence_date: run.date, company_id: run.company_id, recorded_at: p[:at],
          lat: p[:lat], lng: p[:lng], speed_kmh: p[:speed_kmh], heading: p[:heading] }
      end)
    end

    def save_last(vehicle, point, run)
      source = LiveMap::DeviceStatus.source(@device)
      before = ActsAsTenant.without_tenant { VehicleLivePosition.find_by(vehicle_id: vehicle.id) }
      return if LiveMap::DeviceStatus.no_fix?(point) && before.nil?

      status = LiveMap::DeviceStatus.of(point, source:, on_trip: run.present?, prev: previous_fix(before, source))
      place = LiveMap::DeviceStatus.no_fix?(point) ? { lat: before.lat, lng: before.lng } : {}
      row = FIELDS.index_with { point[it] }.merge(place).merge(
        company_id: vehicle.company_id, vehicle_id: vehicle.id, tracking_device_id: @device.id, recorded_at: point[:at],
        occurrence_id: run&.id, occurrence_date: run&.date, source:, device_status: status,
        approximate: point[:approximate] == true, mock: point[:mock] == true, alarm_type: LiveMap::DeviceStatus.alarm(point[:alarm_type], source)
      )
      cols = (row.keys - %i[company_id vehicle_id]).map { |c| "#{c} = EXCLUDED.#{c}" }.join(", ")
      VehicleLivePosition.upsert(row, unique_by: :vehicle_id, on_duplicate: Arel.sql("#{cols} WHERE #{NEWER} AND #{TRACKER_WINS}"))
    end

    # The fix before the newest one (for "moved about 25 m"): the batch's, else the stored report of the same source.
    def previous_fix(before, source)
      prev = @points[-2] if @points.size > 1
      prev ||= { at: before.recorded_at, lat: before.lat, lng: before.lng } if @points.size == 1 && before&.source == source
      prev unless prev.nil? || LiveMap::DeviceStatus.no_fix?(prev)
    end
  end
end
