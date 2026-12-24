# GPS from the Driver app (a batch, oldest first): the points go to the trip on the road (or the bus's run at that time)
# and the bus's last report through the phone's tracking device at the picked company; then the server checks the
# geofence of the next point. Points come only while a trip runs or is coming (the app's rule); without a bus today
# nothing is stored on a bus. Off shift (and not on a trip) nothing is stored at all; on shift with no trip the newest point
# is kept as the driver's own latest place under the picked company (Shift.remember, R16; Live Map: drivers with no vehicle, V4-A4). Returns { recorded:, run_id:, vehicle:, arrived:, shift: }.
module DriverApp
  class RecordPositions < ApplicationService
    def initialize(jwt:, member:, points:)
      @jwt = jwt
      @member = member
      @points = Array(points)
    end

    def call
      points = clean(@points)
      run = Runs.on_the_road(@member)
      vehicle = run&.vehicle || Vehicles.current(@member)&.dig(:vehicle)
      touch_session(nil)
      shift = run.present? || Shift.on?(@jwt.driver_account)
      return { recorded: 0, run_id: run&.id, vehicle: nil, arrived: [], shift: } if !shift || points.empty?

      Shift.remember(@jwt.driver_account, points.last, prev: points[-2], company: @member.company) unless run # on a trip the trace has it
      return { recorded: 0, run_id: run&.id, vehicle: nil, arrived: [], shift: } if vehicle.nil?

      device = device_for(vehicle)
      touch_session(device)
      result = Telematics::Ingest.call(device:, points:, run:)
      arrived = run ? [ ConfirmArrival.call(occ: run, points:) ].compact : []
      { recorded: result[:recorded], run_id: run&.id, vehicle: { id: vehicle.id, plate: vehicle.plate }, arrived:, shift: }
    end

    private

    def clean(points)
      raise ApplicationService::Error.new("The app sent #{points.size} points at once, more than the #{Gps::PROFILE[:max_points]} allowed. Update the app and try again", field_code: "too_long", field: :points) if points.size > Gps::PROFILE[:max_points]

      now = Time.current
      points.filter_map do |raw|
        p = raw.to_h.symbolize_keys
        at = Time.zone.iso8601(p[:at].to_s)
        next if at < now - Gps::MAX_AGE

        accuracy = p[:accuracy_m].presence&.to_f
        { at: [ at, now ].min, lat: Float(p[:lat]), lng: Float(p[:lng]), speed_kmh: known(p[:speed_kmh]), heading: known(p[:heading]),
          battery_pct: p[:battery_pct]&.to_i, gps_signal: Gps.signal(accuracy), gsm_bars: p[:gsm_bars]&.to_i, accuracy_m: accuracy,
          approximate: flag(p[:approximate]), mock: flag(p[:mock]) }
      end.sort_by { it[:at] }
    rescue ArgumentError, TypeError
      raise ApplicationService::Error.new("A location the app sent is not complete. Update the app and try again", code: "invalid", field: :points, details: { points: [ "are not valid" ] })
    end

    # Phones send -1 for an unknown speed / heading.
    def known(value)
      v = value.presence&.to_f
      v unless v&.negative?
    end

    def flag(value) = ActiveModel::Type::Boolean.new.cast(value) == true

    # The phone as a tracking device at the company (one per driver account), fitted to the bus it reports for.
    def device_for(vehicle)
      device = TrackingDevice.find_or_initialize_by(identifier: "driver_app:#{@jwt.driver_account_id}")
      device.assign_attributes(kind: "driver_app", vehicle:, name: @jwt.name.presence || device.name || "Convoy Driver app",
                               report_interval_seconds: Gps::PROFILE[:interval_seconds])
      device.save! if device.changed?
      device
    end

    def touch_session(device)
      session = @jwt.driver_app_session_id && DriverAppSession.find_by(id: @jwt.driver_app_session_id)
      return unless session

      attrs = { last_seen_at: Time.current }
      attrs[:tracking_device_id] = device.id if device && session.tracking_device_id != device.id
      session.update_columns(attrs) # rubocop:disable Rails/SkipsModelValidations
    end
  end
end
