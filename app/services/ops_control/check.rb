# Where one run stands at a time for Ops Control — driver app, started, at the first pick-up, distance, last GPS, ETA — and
# the alerts it raises now (most severe first), as in Convoy OS.
module OpsControl
  class Check
    Hit = Data.define(:kind, :severity, :message)

    attr_reader :occ, :hits, :now, :session, :last_seen

    # session: the driver's current app sign-in (nil = not logged in); last_seen: when the driver was last in the app.
    def initialize(occ, now:, session:, last_seen:)
      @occ = occ
      @now = now
      @session = session
      @last_seen = last_seen
      # Assigned After Start: entered late, so no late / no-show alerts until the driver starts it.
      @hits = done? || occ.after_start? ? [] : find_hits.sort_by { -it.severity }
    end

    # 0 = nothing needs doing (an Info hit such as "early" doesn't count).
    def severity = hits.first&.severity.to_i
    def first_pickup_at = @occ.starts_at
    def done? = @occ.ended?(@now)
    def missed? = @occ.missed_run?(@now)
    def account? = (@occ.driver_id || @occ.operator_driver_id).present?
    def logged_in? = @session.present?
    def arrived_at = first_event&.arrived_at
    def arrived? = arrived_at.present?
    def started? = @occ.started_at.present? || arrived?
    def running? = started? && !done?
    # The driver continues in the main contractor's app: no GPS or stop reaches us until they come back to end the run.
    def on_contractor_app? = @occ.contractor_app_choice == "contractor"
    def not_started? = !started? && !done?

    def ping_at = live&.recorded_at
    def ping_minutes = ping_at && ((@now - ping_at) / 60).floor

    def distance_m
      return nil unless live && first_stop&.dig(:lat)

      Geo.metres([ live.lat, live.lng ], [ first_stop[:lat], first_stop[:lng] ]).round
    end

    # ETA at the first pick-up: when it got there, or (started, fresh GPS) a straight line at 30 km/h from the last position.
    def eta_at
      return arrived_at if arrived?
      return nil unless started? && distance_m && !gps_lost?

      @now + LiveMap.eta_minutes([ live.lat, live.lng ], [ first_stop[:lat], first_stop[:lng] ]).minutes
    end

    def eta_late_minutes = eta_at && ((eta_at - first_pickup_at) / 60).round

    def state
      return "after" if @occ.after_start?
      return "missed" if missed?
      return "completed" if done?
      return "action_now" if severity == 2
      return "at_risk" if severity == 1
      return "on_route" if arrived?
      return "on_the_way" if started?

      logged_in? ? "ready" : "scheduled"
    end

    # Driver App column: not_logged_in / not_started / started / running / ended (no_account: no driver with an app).
    def app
      { status: app_status, started_at: @occ.started_at, ended_at: @occ.ended_at, signed_in_at: @session&.signed_in_at, last_seen_at: @last_seen }
    end

    MOVING_KMH = 3

    # GPS column: at_drop_off (ended), on_contractor_app (tracked in the main contractor's app), no_signal, on_route (stops reached k of n), or the distance to the first pick-up;
    # the last speed and moving ("Moving" / "Not moving": over 3 km/h).
    def gps
      stops = planned.size
      reached = @occ.stop_events.to_a.count { |e| e.arrived_at || e.skipped }
      speed = live&.speed_kmh
      { status: gps_status, last_ping_at: ping_at, distance_m: arrived? || done? ? nil : distance_m, stops_reached: reached, stops:,
        speed_kmh: speed&.round(1), moving: speed.nil? ? nil : speed > MOVING_KMH }
    end

    def route_text
      names = planned.map { it[:name] }
      names.size > 1 ? "#{names.first} to #{names.last}" : names.first
    end

    def live = @occ.vehicle&.live_position
    def planned = @planned ||= Occurrences::Stops.planned(@occ)
    # The Driver app's points (a School Bus run with its school): Point n = index + 1.
    def points = @points ||= Occurrences::Stops.points(@occ)
    def school? = @occ.school_route_id.present? || !!@occ.trip&.school_run?
    def status = @status ||= Status.new(self)

    private

    def app_status
      return "ended" if done? && !missed?
      return "running" if arrived?
      return "started" if started?
      return "no_account" unless account?

      logged_in? ? "not_started" : "not_logged_in"
    end

    def gps_status
      return "at_drop_off" if done?
      return "on_contractor_app" if on_contractor_app?
      return "no_signal" if ping_at.nil? || gps_lost?

      arrived? ? "on_route" : "to_first_pickup"
    end

    # Start Trip Early (over 60 min before the first pick-up): Info only (severity 0), no alarm, until 10 min after the first pick-up.
    def early_hits
      minutes = @occ.early_min.to_i
      return [] unless minutes > DriverApp::Drive::START_EARLY.in_minutes && @now < first_pickup_at + EARLY_SHOWN.minutes

      [ Hit.new("early", 0, "Started early: #{minutes} min before first pick-up (Start Trip Early). No action needed") ]
    end

    def first_stop = planned.first
    def first_event = @occ.stop_events.min_by(&:position)
    def gps_lost? = ping_minutes.to_i >= GPS[0]
    def mins(seconds) = [ (seconds / 60.0).round, 1 ].max
    def level(value, pair) = value >= pair[1] ? 2 : 1

    # On the main contractor's app (chosen after Start) nothing about the road comes to us: no alert.
    # A Dry Run gets no late / no-show / early hits (the driver picks its time before the deadline, V4-D1); its GPS hits stay.
    def find_hits
      return gps_hits if @occ.kind == "dry_run"

      list = early_hits
      return list if on_contractor_app?

      s = first_pickup_at
      to_go = (s - @now) / 60.0
      if arrived?
        late = arrived_at - s
        if late > LATE_AFTER * 60 && @now < arrived_at + LATE_SHOWN.minutes
          list << Hit.new("late", 1, "Reached first pick-up #{mins(late)} min late")
        end
      else
        if account? && !logged_in? && to_go <= LOGIN[0]
          list << Hit.new("login", to_go <= LOGIN[1] ? 2 : 1, "Driver not logged in to the Convoy Driver app")
        end
        if !started? && to_go <= START[0]
          text = to_go.negative? ? "Trip not started. #{mins(-to_go * 60)} min past first pick-up" : "Trip not started. First pick-up in #{mins(to_go * 60)} min"
          text += ". Driver is #{distance_m} m away but has not started" if distance_m && distance_m < NEAR_METRES
          list << Hit.new("start", to_go <= START[1] ? 2 : 1, text)
        end
        if started? && (late = eta_late_minutes) && late > ETA[0]
          list << Hit.new("eta", level(late, [ ETA[0], ETA[1] + 1 ]), "ETA #{eta_at.strftime('%H:%M')}, #{late} min late for first pick-up")
        end
        list << Hit.new("miss", 2, "Not at first pick-up. #{mins(-to_go * 60)} min late") if to_go <= -MISS_AFTER
      end
      list + gps_hits
    end

    def gps_hits
      list = []
      if started? && @occ.gps_off_at
        list << Hit.new("gps_off", 2, "Started without GPS at #{@occ.gps_off_at.in_time_zone.strftime('%H:%M')}")
      end
      if started? && ping_minutes && ping_minutes >= GPS[0]
        list << Hit.new("gps", ping_minutes >= GPS[1] ? 2 : 1, "No GPS for #{ping_minutes} min")
      end
      list
    end
  end
end
