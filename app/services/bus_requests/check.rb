# The bus answer of a request in words (Convoy OS amRow / amFit): Bus Found, Same Bus, Different Bus, No Bus, Seat Freed,
# No Plan Yet. All of it comes from RouteFit::MoveCheck through BusRequests::BusAnswers: the list reads the stored rows
# (`call`, no road call), the drawer and Accept work it out live (`live`, `places`). A renewal whose child already rides
# is Covered on its current route; an accepted request shows the seat held. The session that needs the office most
# decides the label. One instance per page.
module BusRequests
  class Check
    LABELS = { "same_bus" => [ "Same Bus", "success" ], "bus_found" => [ "Bus Found", "success" ], "seat_freed" => [ "Seat Freed", "neutral" ],
               "not_on_route" => [ "No Route", "neutral" ], "other_bus" => [ "Different Bus", "warning" ], "no_plan" => [ "No Plan Yet", "neutral" ],
               "no_location" => [ "Not Checked", "neutral" ], "no_bus" => [ "No Bus", "danger" ] }.freeze
    RANK = Hash.new(0).merge("other_bus" => 1, "no_plan" => 2, "no_location" => 3, "no_bus" => 4).freeze

    def initialize(school, today: Date.current)
      @answers = BusAnswers.new(school, today:)
      @today = today
      @stale = false
    end

    # A stored answer read by `call` was missing or out of date: the caller queues BusRequestAnswersJob.
    def stale? = @stale

    # "Service check uses <plan> (current)", or nil: "No AM route plan with routes yet".
    def plan_text(date = @today)
      plan = @answers.routes.plan_or_latest("AM", date) or return nil
      "#{plan.name}#{' (current)' if plan.state(date) == 'current'}"
    end

    # From the stored answers, for a list. `checking` = being worked out again.
    def call(req)
      return other(req) unless @answers.reviewed?(req)

      old = @answers.stale?(req)
      @stale ||= old
      summary(req, checking: old)
    end

    # Worked out now and stored, with what each session looks like (route_fit).
    def live(req)
      return other(req) unless @answers.reviewed?(req)

      reviews = @answers.refresh([ req ], force: true).fetch(req)
      summary(req).merge(sessions: reviews.to_h { [ it.ask.session, detail(it) ] })
    end

    # Where the child goes on accepting: the best bus per session that has one. Seats held since are counted again.
    def places(req)
      @answers.routes.holds_changed!
      @answers.reviews([ req ]).fetch(req).filter_map do |v|
        next unless (b = v.best) && v.ask.operation == "join"

        { session: v.ask.session, school_route_id: b[:id], route_label: b[:label], kind: b[:joins_stop] ? "fits" : "new", stop_name: stop_text(b), delta_minutes: b[:net] }
      end
    end

    # A seat free beyond the buffer at an existing stop (or the child's current route).
    def seat?(check, buffer)
      check && check[:covered] && (check[:current] || check[:free].to_i > buffer.to_i)
    end

    private

    def summary(req, checking: false)
      rows = req.sessions.sort_by(&:session)
      return pending if rows.empty? && checking
      return { code: "no_change", label: "No Change", tone: "neutral", summary: "The bus stays the same", covered: false, current: false, checking:, answers: [] } if rows.empty?

      worst = rows.map(&:answer).max_by { RANK[it] }
      label, tone = LABELS.fetch(worst)
      legs = rows.sum(&:straight_line_legs)
      with_plan = rows.reject { it.answer == "no_plan" }
      { code: worst, label:, tone:, current: false, reason: rows.filter_map(&:reason).min,
        covered: with_plan.any? && with_plan.all?(&:joins_stop), free: rows.select(&:best_route_id).reject { it.operation == "leave" }.map { it.seats_left + 1 }.min,
        summary: (rows.map { text(it) } + (legs.zero? ? [] : [ "straight-line estimate" ])).join(" | "),
        travel_times: legs.zero? ? "road" : "estimate", straight_line_legs: legs, checked_at: rows.map(&:checked_at).min, checking:, answers: rows.map { answer(it) } }
    end

    def pending
      { code: "checking", label: "Not Checked", tone: "neutral", summary: "Looking for a bus", covered: false, current: false, checking: true, answers: [] }
    end

    def answer(row)
      { session: row.session, operation: row.operation, answer: row.answer, label: LABELS.dig(row.answer, 0), reason: row.reason, route_id: row.best_route_id, route: row.route_label,
        current_route: row.current_label, joins_stop: row.joins_stop, stop: row.stop_name, tm: row.stop_time_hm, seats_left: row.seats_left, delta: row.net_minutes,
        cost: row.cost, riders_changed: row.riders_changed, largest_change: row.largest_change, straight_line_legs: row.straight_line_legs }
    end

    def text(row)
      case row.answer
      when "same_bus" then row.route_label
      when "bus_found" then "#{row.route_label}, #{row.joins_stop ? 'same stop as a neighbour' : 'new stop'}"
      when "other_bus" then "#{row.route_label} instead of #{row.current_label}"
      when "seat_freed" then "Comes off #{row.current_label}"
      when "no_bus" then "#{row.session}: no bus can take this"
      when "not_on_route" then "#{row.session}: not on a route"
      when "no_location" then "#{row.session}: address not on the map"
      else "#{row.session}: no route plan on this date"
      end
    end

    # One session in the drawer. `kind` keeps Route Fit's words: fits (joins a stop), new (a new stop), full, area, none.
    def detail(v)
      base = { operation: v.ask.operation, answer: v.answer }
      case v.answer
      when "no_location" then return base.merge(kind: "area", impact: [ "No map location for the address" ])
      when "no_plan" then return base.merge(kind: "none", impact: [ "No #{v.ask.session} route plan on that date, so this session is not checked" ])
      when "not_on_route" then return base.merge(kind: "none", impact: [ "Not on #{v.ask.session == 'PM' ? 'an afternoon' : 'a morning'} route" ])
      when "seat_freed"
        gone = "#{v.current[:name]} is no longer a stop" if v.current[:alone]
        return base.merge(kind: "off", route: v.current[:route], label: v.current[:label], stop: v.current[:name], free: v.best[:free], impact: [ "One more seat free", gone ].compact)
      end
      legs = { travel_times: v.straight_line_legs.zero? ? "road" : "estimate", straight_line_legs: v.straight_line_legs }
      if v.answer == "no_bus"
        return base.merge(legs, kind: "area", impact: [ "No route can reach the child in time" ]) if v.full.empty?

        return base.merge(legs, kind: "full", label: v.full.first[:label], routes: v.full.first(3).pluck(:label), impact: [ "No bus that can reach the child has a free seat" ])
      end
      b = v.best
      base.merge(legs, kind: b[:joins_stop] ? "fits" : "new", route: b[:id], label: b[:label], stop: stop_text(b), tm: Clock.hm(b[:tm]), free: b[:free] + 1, delta: b[:net],
                       cost: b[:cost], impact: impact(v, b),
                       alts: v.result[:list].select { it[:ok] && it != b }.first(2).map { { route: it[:id], label: it[:label], delta: it[:net], free: it[:free] + 1 } })
    end

    def impact(v, best)
      n, min = best.values_at(:riders_changed, :largest_change)
      [ n.zero? ? "No one else changes" : "#{n} #{n == 1 ? 'student' : 'students'} change by #{'up to ' if min > 1}#{min} min",
        ("Arrives at school #{TimeText.hm(best[:end])}" if v.ask.session == "AM") ].compact
    end

    def stop_text(best)
      return best[:stop] if best[:joins_stop]

      i = best[:rows].index { it[:tag] == "new" }
      "New stop at the child’s block#{", after #{best[:rows][i - 1][:name]}" if i.positive?}"
    end

    # Not looked at any more, or never: the current route, the seat held, or nothing.
    def other(req)
      if %w[Accepted Active].include?(req.live_status) && req.places.any?
        return { code: "seat_held", label: "Seat held", tone: "success", covered: true, current: false,
                 summary: req.places.map { "#{it.session} #{it.route_label}, #{it.stop_name}" }.join(" | "), sessions: {} }
      end
      return unless req.kind == "new" && Accept::ELIGIBLE.include?(req.live_status) && (route = @answers.stays_on(req))

      { code: "covered", label: "Covered", tone: "success", covered: true, current: true, summary: "#{route} | current route", sessions: {} }
    end
  end
end
