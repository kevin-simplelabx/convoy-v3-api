# The running routes a bus answer is worked out on (Convoy OS rfRoutes): the session's route plan in use on a date, each
# route's stops with times, riders and their postal codes, and its free seats — seats less riders, less seats held (`held`),
# plus riders gone by then. The arrival window and max journey come from the
# year's Bus Sessions, else the plan's own settings. One instance per page or job: plans and riders are read once.
module RouteFit
  class Routes
    def initialize(school)
      @school = school
      @in_use = {}
      @loaded = {}
    end

    # The plan in use on the date, or nil.
    def plan(session, date)
      list(session).find { it.in_use && it.effective_from <= date && (it.effective_to.nil? || it.effective_to >= date) }
    end

    # The plan in use on the date, else the latest one with routes.
    def plan_or_latest(session, date) = plan(session, date) || list(session).max_by(&:id)

    # { plan:, routes:, school: [lat, lng], p:, digest: } for RouteFit::MoveCheck, or nil when no plan is in use that day.
    def on(session, date) = @in_use.fetch([ session, date ]) { @in_use[[ session, date ]] = (plan = plan(session, date)) && shape(plan, session, date) }

    # The same for one plan. except: a request whose own held seat does not count.
    def shape(plan, session, date, except: nil)
      return unless @school.lat

      full = load(plan)
      held = held_on(full, session, except)
      routes = full.routes.reject(&:hidden).filter_map do |r|
        stops = r.stops.select { it.riders.any? && it.scheduled_time && it.lat }
        next if stops.empty?

        on_board = r.stops.flat_map { |s| s.riders.map(&:rid) }
        gone = on_board.count { (e = riders.dig(it, 1)) && e < date }
        { id: r.id, label: r.label, free: (r.student_seats || r.seats || r.capacity).to_i - on_board.size - held.fetch(r.label, 0) + gone,
          start: r.start_time, end: r.end_time,
          stops: stops.map do |s|
            { id: s.id, name: s.name, ll: [ s.lat.to_f, s.lng.to_f ], tm: s.scheduled_time, riders: s.riders.map(&:rid).sort,
              postals: s.riders.filter_map { riders.dig(it.rid, 0)&.gsub(/\D/, "") }.uniq.sort }
          end }
      end
      out = { plan:, routes:, school: [ @school.lat.to_f, @school.lng.to_f ], p: limits(plan, session, date) }
      out.merge(digest: Digest::MD5.hexdigest([ plan.id, *out.values_at(:routes, :school, :p) ].to_json))
    end

    # { rid => route label } of the plan running on the date (else the latest one).
    def riding(session, date)
      return {} unless (plan = plan_or_latest(session, date))

      (@riding ||= {})[plan.id] ||= load(plan).routes.flat_map { |r| r.riders.map { [ it.rid, r.label ] } }.to_h
    end

    # The route holding a seat for the request on the session, or nil.
    def held(req, session) = holds.find { it.bus_request_id == req.id && it.session == session }&.picked_route_label

    # Forget the held seats: another request was accepted since.
    def holds_changed!
      @holds = nil
      @in_use = {}
    end

    private

    # { route label => seats held }. By label: a plan split on a date is a copy, so the held seat's route id is the one of the
    # plan before it. A child already on that bus takes a seat as its rider.
    def held_on(plan, session, except)
      on_board = plan.routes.flat_map { |r| r.riders.map { [ it.rid, r.label ] } }.to_h
      holds.select { it.session == session && it.bus_request_id != except&.id }.reject do |h|
        now = on_board[h.bus_request.school_rider&.rid]
        h.operation == "move" ? now == h.picked_route_label : now
      end.map(&:picked_route_label).tally
    end

    def list(session)
      @list ||= {}
      @list[session] ||= @school.plans.where(session: session.downcase).where(SchoolRoute.where("school_routes.school_plan_id = school_plans.id").arel.exists).to_a
    end

    def load(plan)
      @loaded[plan.id] ||= plan.tap { ActiveRecord::Associations::Preloader.new(records: [ it ], associations: { routes: [ :riders, { stops: :riders } ] }).call }
    end

    def riders = @riders ||= SchoolRider.where(school: @school).pluck(:rid, :postal, :ends_on).to_h { [ it[0], it[1..] ] }

    # The buses picked for accepted and confirmed requests that are not in the route plans yet: the first invoice or the
    # parent's answer is still to come, or there was no plan to write to.
    def holds
      @holds ||= BusRequestSession.picked.where(operation: %w[join move]).joins(:bus_request)
                                  .where(bus_requests: { school_id: @school.id, status: %w[Accepted Active] }).where("bus_requests.planned_ok IS NOT TRUE")
                                  .includes(bus_request: [ :school_rider, { first_bill: :payments } ]).to_a
                                  .select { %w[Accepted Active].include?(it.bus_request.live_status) }
    end

    def years = @years ||= @school.academic_years.includes(:bus_sessions).to_a

    def limits(plan, session, date)
      am = session == "AM"
      year = years.find { it.starts_on <= date && date <= it.ends_on }
      bs = year&.bus_sessions&.find { !it.cca && it.direction == (am ? "to_school" : "to_home") }
      params = plan.params || {}
      win = Array(params[am ? "amWin" : "pmWin"]).map { it.to_s.match?(/\A\d{1,2}:\d{2}\z/) ? Clock.minutes(it.to_s) : nil }
      { arr_from: am ? bs&.arrive_from || win[0] : nil, arr_to: am ? bs&.arrive_to || win[1] : nil,
        hard_cap: bs&.max_journey_minutes || params["hardCap"], base_dwell: params["baseDwell"], per_student: params["perStudent"] }
    end
  end
end
