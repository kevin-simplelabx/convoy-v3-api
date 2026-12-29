# The bus for a request, per session (V9-R4 / R7): RouteFit::MoveCheck on the plan in use from the request's date.
# `reviews` is worked out live (the drawer) and `review` for one request (the map panel V9-E1, Accept / Confirm); `refresh` stores the answers in bus_request_sessions,
# which the Requests list reads. `stale?` compares digests, from the database only.
module BusRequests
  class BusAnswers
    # Raise it when RouteFit::MoveCheck or the words of an answer change: every stored answer is then worked out again.
    ENGINE = 1
    # An answer with straight-line legs is tried again after this (the road service may have been down).
    RETRY_ESTIMATE = 1.hour
    PENDING = [ "Requested", "Under Review", "Not Agreed", "Waitlisted", "Accepted" ].freeze

    Review = Data.define(:ask, :state, :plan, :plan_digest, :result) do
      def best = result && result[:list].find { it[:id] == result[:best] }
      def current = result && result[:current]

      def answer
        return state unless state == "ok"
        return current ? "seat_freed" : "not_on_route" if ask.operation == "leave"
        return "no_bus" unless best

        current.nil? ? "bus_found" : best[:current] ? "same_bus" : "other_bus"
      end

      # Why no bus can take the child: full when at least one could but for its seats.
      def reason = answer == "no_bus" ? (full.any? ? "full" : "long") : nil

      # Legs with no road time behind the answer; none when the child joins a stop and nothing else moves.
      def straight_line_legs
        return 0 if result.nil? || (best && best[:joins_stop] && best[:cost].zero?)

        result[:straight_line_legs]
      end

      def full = result[:list].select { it[:why].pluck(:code) == %w[full] }
    end

    attr_reader :routes

    def initialize(school, today: Date.current)
      @school = school
      @today = today
      @routes = RouteFit::Routes.new(school)
    end

    # Is a bus answer worked out for it? Not for a renewal whose child already rides (it stays on its bus).
    def reviewed?(req) = open?(req) && !(req.kind == "new" && stays_on(req))

    # Still to be decided: an open request, a lapsed offer (Re-offer) or one waiting for the parent.
    def open?(req)
      st = req.live_status
      return st == "Requested" if req.kind == "stop"
      return OPEN.include?(st) || req.waiting_for_parent? if req.kind != "new"

      Accept::ELIGIBLE.include?(st)
    end

    # The route a renewing child already rides, or nil.
    def stays_on(req)
      return unless req.renew && req.school_rider

      date = from(req.start_on)
      @routes.riding("AM", date)[req.school_rider.rid] || @routes.riding("PM", date)[req.school_rider.rid]
    end

    # Live, one road call for all of them. { request => [Review] }
    def reviews(reqs) = work_out(reqs.index_with { Sessions.of(it) })

    # These sessions of one request, nothing stored. at: { route id => place of the new stop, 0 = first }.
    def review(req, asks, at: {}) = work_out({ req => asks }, at:)[req]

    # The day the plan is read for: the date asked, or today when it has passed.
    def from(date) = [ date, @today ].compact.max

    def refresh(reqs, force: false)
      reqs = reqs.select { reviewed?(it) && (force || stale?(it)) }
      return {} if reqs.empty?

      out = reviews(reqs)
      BusRequestSession.transaction { out.each { |req, list| store(req, list) } }
      out
    end

    # Every request of the school that waits for an answer (the job).
    def refresh_pending(force: false)
      @school.bus_requests.where(status: PENDING).includes(:school_rider, :sessions, first_bill: :payments).find_in_batches(batch_size: 100) { refresh(it, force:) }
    end

    # Stored answers that no longer match the request or the plan in use on its date.
    def stale?(req)
      asks = Sessions.of(req)
      rows = req.sessions.index_by(&:session)
      return true if rows.keys.sort != asks.map(&:session).sort

      asks.any? do |ask|
        row = rows[ask.session]
        row.request_digest != digest(ask) || row.plan_digest != @routes.on(ask.session, from(ask.on))&.dig(:digest) ||
          (row.straight_line_legs.positive? && row.checked_at < RETRY_ESTIMATE.ago)
      end
    end

    private

    # { key => [Ask] } → { key => [Review] }
    def work_out(asks, at: {})
      todo = asks.transform_values { |list| list.map { |ask| [ ask, ask.home[:ll] || ask.operation == "leave" ? @routes.on(ask.session, from(ask.on)) : nil ] } }
      inputs = todo.flat_map { |req, list| list.filter_map { |ask, on| input(req, ask, on) if on } }
      road = RouteFit::Road.for(*inputs.reject { it[:op] == "leave" })
      todo.to_h { |req, list| [ req, list.map { |ask, on| answer(req, ask, on, road, at) } ] }
    end

    # A seat already held for the request itself (it waits for the parent) is free for it.
    def input(req, ask, on)
      mine = @routes.held(req, ask.session)
      routes = on[:routes].map { |r| r[:label] == mine && r[:stops].none? { it[:riders].include?(ask.rid) } ? r.merge(free: r[:free] + 1) : r }
      { session: ask.session, op: ask.operation, rid: ask.rid, home: ask.home, stop_name: ask.stop_name, school: on[:school], p: on[:p], routes: }
    end

    def answer(req, ask, on, road, at)
      return Review.new(ask:, state: "no_location", plan: nil, plan_digest: nil, result: nil) if ask.home[:ll].nil? && ask.operation != "leave"
      return Review.new(ask:, state: "no_plan", plan: nil, plan_digest: nil, result: nil) unless on

      Review.new(ask:, state: "ok", plan: on[:plan], plan_digest: on[:digest], result: RouteFit::MoveCheck.call(**input(req, ask, on), at:, road:))
    end

    def digest(ask) = ::Digest::MD5.hexdigest([ ENGINE, ask.operation, ask.rid, ask.home, ask.stop_name ].to_json)

    def store(req, list)
      BusRequestSession.where(bus_request_id: req.id).where.not(session: list.map { it.ask.session }).delete_all
      if list.any?
        rows = list.map { row(req, it) }
        BusRequestSession.upsert_all(rows, unique_by: %i[bus_request_id session], update_only: rows.first.keys - %i[company_id bus_request_id session]) # rubocop:disable Rails/SkipsModelValidations
      end
      req.sessions.reset
    end

    # Leaves the bus picked (picked_*, BusRequests::Picks) alone.
    def row(req, v)
      b = v.best || {}
      { company_id: req.company_id, bus_request_id: req.id, session: v.ask.session, operation: v.ask.operation, answer: v.answer, reason: v.reason,
        best_route_id: b[:id], route_label: b[:label], current_label: v.current&.dig(:label), joins_stop: b[:joins_stop] || false,
        stop_name: b[:joins_stop] ? b[:stop] : (v.ask.stop_name if b[:place]), place: b[:place], stop_time: b[:tm], seats_left: b[:free], net_minutes: b[:net],
        cost: b[:cost], riders_changed: b[:riders_changed], largest_change: b[:largest_change], straight_line_legs: v.straight_line_legs,
        plan_id: v.plan&.id, plan_digest: v.plan_digest, request_digest: digest(v.ask), checked_at: Time.current }
    end
  end
end
