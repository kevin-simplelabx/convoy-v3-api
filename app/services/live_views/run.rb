# One run on a Live Ops view: its status by the clock and the driver's taps, what needs attention, the route / site it is
# filtered by, its row, its line and bus on the map. The prototype's status comes from the timetable only; here a run the
# driver started is Running and one they ended is Ended, whatever the clock says.
module LiveViews
  class Run
    STATUSES = %w[scheduled on_the_way running ended missed cancelled].freeze
    OPEN = %w[scheduled on_the_way running].freeze

    attr_reader :occ

    def initialize(occ, now:, sites:, site_of_school:)
      @occ = occ
      @now = now
      @sites = sites
      @site_of_school = site_of_school
    end

    def key = occ.decorate.key
    def kind_name = KIND_NAMES[occ.kind]

    # cancelled (or skipped) > missed (nobody started it in time) > ended (driver ended, completed, or past its end and never started) > running (started, or its
    # start passed) > on_the_way (starts within 30 min) > scheduled.
    def status
      @status ||=
        if occ.cancelled? || occ.skipped? then "cancelled"
        elsif occ.missed_run?(@now) then "missed"
        elsif occ.completed? || occ.ended_at || (occ.started_at.nil? && @now > occ.ends_at) then "ended"
        elsif occ.started_at || @now >= occ.starts_at then "running"
        elsif @now >= occ.starts_at - ON_THE_WAY then "on_the_way"
        else "scheduled"
        end
    end

    def open? = OPEN.include?(status)
    def starts_in = ((occ.starts_at - @now) / 60.0).ceil

    # What needs attention on a run not ended or cancelled: [{ code, message, minutes? }].
    def attention
      @attention ||= open? ? reasons : []
    end

    # Route = the shuttle's Route Label, the School Bus route label, else the trip name.
    def route
      return occ.school_route.label if occ.school_route

      occ.trip.route_label.presence || occ.trip.title
    end

    # The client's site the run is for: the trip's site, or for a School Bus route the site linked to its school.
    def site
      @site ||=
        if occ.school_route then @site_of_school[occ.school_route.plan.school_id]
        else @sites.find { it.id == occ.trip.client_site_id }
        end
    end

    def driver = @driver ||= occ.decorate.driver_info
    def vehicle_value = occ.vehicle_id ? occ.vehicle_id.to_s : "none"

    def row
      d = occ.decorate
      { id: occ.id, key:, date: occ.date, trip_label: occ.trip_label, title: d.title, route:, kind: occ.kind, kind_name:,
        site: site && { id: site.id, name: site.name }, start_time_hm: occ.start_time_hm, end_time_hm: occ.end_time_hm,
        starts_at: occ.starts_at, ends_at: occ.ends_at, started_at: occ.started_at, ended_at: occ.finished_at,
        vehicle: occ.vehicle && { id: occ.vehicle.id, plate: occ.vehicle.plate, ownership: occ.vehicle.ownership },
        driver: driver&.slice(:kind, :id, :name), status:, attention: }
    end

    # The run's points with a place, [[lat, lng]] in travel order.
    def points
      @points ||= Occurrences::Stops.points(occ).filter_map { |p| [ p[:lat].to_f, p[:lng].to_f ] if p[:lat] && p[:lng] }
    end

    # The bus on the map (running or on the way): its live position when the device reported in the last 10 min, else where
    # the timetable puts it along the stops (on the way = at the first stop). Nil when neither is known. device_status = the Live
    # Map ring (V6-B2: a phone also off_shift / location_off with location_off { reason, since } and off_shift_since); reports =
    # LiveMap::DriverReports of the board's runs (LiveMap.phone_account), loaded once.
    def bus(reports = nil)
      return unless status.in?(%w[running on_the_way])

      base = { key:, id: occ.id, title: occ.decorate.title, plate: occ.vehicle&.plate, driver_name: driver&.dig(:name), status: }
      if (gps = live_position)
        ring = LiveMap.run_ring(occ, @now, reports:)
        return base.merge(lat: gps.lat, lng: gps.lng, source: "gps", recorded_at: gps.recorded_at, device_status: ring[:status],
                          location_off: ring[:location_off], off_shift_since: ring[:off_shift_since],
                          heading: ring[:status] == "moving" ? gps.heading : nil)
      end
      return if points.size < 2

      lat, lng = timetable_point
      base.merge(lat:, lng:, source: "timetable", recorded_at: nil, device_status: nil, location_off: nil, off_shift_since: nil, heading: nil)
    end

    private

    def reasons
      list = []
      if occ.vehicle_id.nil? then list << { code: "no_vehicle", message: "No vehicle assigned" }
      elsif driver.nil? then list << { code: "no_driver", message: "No driver on #{occ.vehicle.plate}" }
      end
      if (shift = occ.shift_minutes).nonzero?
        list << { code: "time_changed", minutes: shift, message: "Time changed today (#{shift.positive? ? '+' : '−'}#{shift.abs} min)" }
      end
      if status == "scheduled" && occ.vehicle_id.nil? && starts_in <= STARTS_SOON.in_minutes
        list << { code: "starts_soon", minutes: starts_in, message: "Starts in #{starts_in} min" }
      end
      list
    end

    def live_position
      gps = occ.vehicle&.live_position
      return if gps.nil? || gps.recorded_at <= @now - LiveMap::OFFLINE_AFTER
      return if gps.lat.to_f.zero? && gps.lng.to_f.zero?

      gps
    end

    # Share of the run's time gone, laid along the stops (equal legs, as the prototype).
    def timetable_point
      span = [ occ.ends_at - occ.starts_at, 60 ].max
      share = status == "on_the_way" ? 0.0 : ((@now - occ.starts_at) / span).clamp(0.0, 1.0)
      seg = share * (points.size - 1)
      i = [ seg.floor, points.size - 2 ].min
      part = seg - i
      a = points[i]
      b = points[i + 1]
      [ (a[0] + ((b[0] - a[0]) * part)).round(6), (a[1] + ((b[1] - a[1]) * part)).round(6) ]
    end
  end
end
