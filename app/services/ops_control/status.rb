# Ops Overview (V5-D3): where a run stands in the Driver app's words (trip status), kept apart from what the device
# sends (device status), so "the trip is late" is not mixed up with "the phone is not sending".
# Trip steps (Driver app buttons): not_started → at_standby (Arrive at Standby Location tapped, a separate standby area only:
# School Run / School Bus runs have none, Occurrences::Standby) → to_point (On The Way to Point 1 / Going to Point n) →
# at_point (Arrived at Point n, until the driver leaves it; the last point stays) → ended. Point n = the Driver app's
# number (Occurrences::Stops.points, a School Bus run with its school).
# Device: app_not_open (no Driver app sign-in) → signed_off (run done) → no_gps (last fix over 180 s ago) → online.
module OpsControl
  class Status
    NO_GPS_AFTER = 180 # seconds
    NOT_RIDING = %w[bus_not_required not_boarding].freeze

    def initialize(check)
      @c = check
      @occ = check.occ
      @now = check.now
      @points = check.points
      @events = @occ.stop_events.index_by(&:position)
    end

    def points_total = @points.size
    def points_done = @points.count { reached?(it) }

    # Index of the last point reached (arrived or skipped), nil before Point 1.
    def last_reached = @last_reached ||= @points.rindex { reached?(it) }

    def at_point?
      k = last_reached or return false
      e = @events[@points[k][:position]]
      next_point.nil? || (e.arrived_at.present? && e.departed_at.nil? && !e.skipped)
    end

    # The point the bus heads to: the first not reached after the last reached one (road pins skipped).
    def next_point
      from = last_reached ? last_reached + 1 : 0
      @points[from..].find { !reached?(it) && !it[:waypoint] }
    end

    def standby?
      @occ.standby_arrived_at.present? && @occ.standby_left_at.nil? && last_reached.nil?
    end

    def trip
      base = { step: step, point_no: nil, stop_name: nil, distance_m: nil, eta_at: nil, points_done:, points_total:, report_by: nil,
               picking_up: nil, first_pickup_at: @c.first_pickup_at, app_open: @c.logged_in?, ended_at: nil,
               on_contractor_app: @c.on_contractor_app? }
      case base[:step]
      when "ended" then base.merge(ended_at: @occ.finished_at || @occ.ends_at)
      when "at_standby" then base.merge(report_by: report_by)
      when "at_point"
        p = @points[last_reached]
        base.merge(point_no: last_reached + 1, stop_name: p[:name], picking_up: @c.school? && p[:pickup] ? picking_up(p) : nil)
      when "to_point"
        p = next_point
        base.merge(point_no: p && (@points.index(p) + 1), stop_name: p&.dig(:name), distance_m: distance_to(p), eta_at: eta_to(p))
      else base
      end
    end

    def step
      return "ended" if @c.done? && !@c.missed?
      return "not_started" unless @c.started?
      return "at_standby" if standby?
      return "to_point" if last_reached.nil?

      at_point? ? "at_point" : "to_point"
    end

    def device
      live = @c.live
      fix = live&.recorded_at
      status = if !@c.logged_in? then "app_not_open"
      elsif @c.done? then "signed_off"
      elsif fix.nil? || @now - fix > NO_GPS_AFTER then "no_gps"
      else "online"
      end
      urgent = case status
      when "app_not_open" then @c.account? && !@c.done? && @now >= @c.first_pickup_at - LOGIN[0].minutes
      when "no_gps" then !@c.on_contractor_app?
      else false
      end
      { status:, urgent:, source: live&.source || "phone", last_seen_at: @c.last_seen, last_fix_at: fix,
        moving: status == "online" ? live.device_status == "moving" : nil }
    end

    # The vehicle's last position for Locate; gps_lost_minutes when nothing came for over 180 s on a run not done. device_status
    # = the Live Map ring (V6-B2: a phone also off_shift / location_off, with location_off { reason, since } and off_shift_since).
    def position
      live = @c.live or return nil
      lost = !@c.done? && @now - live.recorded_at > NO_GPS_AFTER
      ring = LiveMap.run_ring(@occ, @now)
      { lat: live.lat.to_f, lng: live.lng.to_f, recorded_at: live.recorded_at, source: live.source, device_status: ring[:status],
        location_off: ring[:location_off], off_shift_since: ring[:off_shift_since],
        gps_lost_minutes: lost ? ((@now - live.recorded_at) / 60).round : nil,
        google_maps_url: "https://www.google.com/maps/search/?api=1&query=#{format('%.6f', live.lat)},#{format('%.6f', live.lng)}" }
    end

    # The drawer's stops: each point with its planned time, when it was done, which one is current / next (about when),
    # and for school trips the students there (counts only; names stay in School Live Ops).
    def stops
      current = step == "at_point" ? last_reached : nil
      nxt = @c.done? ? nil : next_point
      @points.each_with_index.map do |p, i|
        e = @events[p[:position]]
        state = if i == current then "current"
        elsif reached?(p) then "done"
        elsif p.equal?(nxt) then "next"
        else "upcoming"
        end
        { number: i + 1, position: p[:position], name: p[:name], lat: p[:lat]&.to_f, lng: p[:lng]&.to_f, kind: kind(p), school: p[:school],
          planned_at: LiveMap.at_minute(@occ, p[:planned_minute]), state:, done_at: e&.arrived_at || e&.skipped_at, skipped: e&.skipped || false,
          about_at: state == "next" ? eta_to(p) || LiveMap.at_minute(@occ, p[:planned_minute]) : nil,
          students: @c.school? ? students_at(p) : nil }
      end
    end

    # Totals for school trips: boarded (got on, still on or got off) of expected (not riding left out).
    def students
      return nil unless @c.school?

      riding = passengers.reject { it[:state].in?(NOT_RIDING) }
      on = riding.count { it[:state] == "boarded" }
      boarded = riding.count { it[:state].in?(%w[boarded alighted]) }
      { total: riding.size, boarded:, on_board: on, no_show: riding.count { it[:state] == "not_boarded" },
        not_riding: passengers.size - riding.size, all_dropped_off: @c.done? && boarded.positive? && on.zero? }
    end

    # The children on a school trip (Occurrences::Passengers), loaded once; [] for other runs.
    def passengers = @passengers ||= @c.school? ? Occurrences::Passengers.call(@occ, points: @points) : []

    private

    def reached?(p) = @events[p[:position]]&.reached? || false

    def report_by
      info = Occurrences::Standby.for(@occ, points: @c.planned)
      info && LiveMap.at_minute(@occ, info.report_minute)
    end

    def kind(p)
      return "via" if p[:waypoint]
      return "both" if p[:pickup] && p[:dropoff]

      p[:dropoff] ? "drop_off" : "pick_up"
    end

    def fresh_fix?
      live = @c.live
      live && @now - live.recorded_at <= NO_GPS_AFTER
    end

    def distance_to(p)
      live = @c.live
      return nil unless live && p&.dig(:lat)

      Geo.metres([ live.lat, live.lng ], [ p[:lat], p[:lng] ]).round
    end

    def eta_to(p)
      return nil unless fresh_fix? && p&.dig(:lat) && @c.started? && !@c.done?

      @now + LiveMap.eta_minutes([ @c.live.lat, @c.live.lng ], [ p[:lat], p[:lng] ]).minutes
    end

    # Children to pick up at the point now (not riding left out).
    def picking_up(p) = students_at(p)&.dig(:expected)

    def students_at(p)
      return nil unless p[:pickup]

      here = passengers.select { it[:pickup_position] == p[:position] && !it[:state].in?(NOT_RIDING) }
      return nil if here.empty?

      { expected: here.size, boarded: here.count { it[:state].in?(%w[boarded alighted]) }, no_show: here.count { it[:state] == "not_boarded" } }
    end
  end
end
