# A confirmed bus request written into the route plans of its session from its date (port of logic/plan-changes.js):
# the plan in use that day is split (it ends the day before; a copy with the change runs from the date to where it
# ran) and every later adopted plan of the session gets the change too. join (a new child or a session added) and
# move (a new address) put the child where RouteFit::MoveCheck says (V9-R4, `write` of logic/move-check.js): the picked
# bus and place when it can take the child, else the best bus — the same block's stop, or a new stop with the times
# around it moved; drop (a session removed) and leave (after the last day) take the child off (an empty stop goes) and
# keep every time. Nothing changes when no bus of the plan in use that day can take the child. Runs on the Scheduler
# re-sync once everything is committed.
# Returns { ok:, txt:, impact:, plans:, bus: (where the child is now, as BusRequests::Picks.write takes it), routes: [Changed], later: [plans] }.
module Plans
  class ApplyChange < ApplicationService
    OPS = %w[join move drop leave].freeze
    # A route whose riders or times changed: its id now, its id before the split (nil = not split), and how it was (RouteChanges::Shape).
    Changed = Data.define(:id, :old_id, :base)

    # change: { session: "AM" | "PM", from:, rid:, op:, home: { ll: [lat, lng], postal: }, stop_name:, route_id:, place: }
    # route_id / place: the bus picked and the new stop's place in its order (0 = first), as MoveCheck gave them.
    def initialize(school, change, request: nil)
      @school = school
      @c = change
      @request = request
    end

    def call
      d = @c[:from]
      key = @c[:session].downcase
      plans = @school.plans.where(session: key, in_use: true).includes(routes: [ { stops: :riders }, :vehicle_changes, :prices ]).order(:effective_from).to_a
      cur = plans.find { it.routes.any? && it.effective_from <= d && (it.effective_to.nil? || it.effective_to >= d) }
      return { ok: false, txt: "No #{@c[:session]} route plan in use on #{fmt(d)}. Add the child when planning" } unless cur

      # The copy of a split plan has new route ids; a route keeps its number.
      @number = SchoolRoute.where(id: @c[:route_id]).pick(:number) if @c[:route_id]
      out = nil
      @bases = {}
      SchoolPlan.transaction(requires_new: true) do # the caller may hold a transaction: a rollback here is only ours
        tgt = cur.effective_from == d ? cur : split(cur, d)
        later = plans.select { it != cur && it.effective_from > d && it.routes.any? }
        res = nil
        touched = [ cur, tgt ]
        [ tgt, *later ].each do |p|
          if %w[leave drop].include?(@c[:op])
            keep_bases(p, d) if p == tgt
            row = SchoolRouteRider.find_by(school_route_id: p.routes.map(&:id), rid: @c[:rid]) if p == tgt
            had = remove(p)
            res = { kind: had ? "off" : "none", bus: row && { id: row.school_route_id, label: row.school_route.label } } if p == tgt
            touched << p if had
            next
          end
          r1 = put(p, place: p == tgt ? @c[:place] : nil)
          if r1.nil? && p == tgt
            out = { ok: false, txt: @c[:op] == "move" ? "The new address does not fit a running #{@c[:session]} route, so the old pick-up stays until replanned" : "Does not fit a running #{@c[:session]} route. Add the child when planning" }
            raise ActiveRecord::Rollback
          end
          next unless r1

          touched << p
          res = r1 if p == tgt || res.nil?
        end
        if res && res[:kind] == "none"
          out = { ok: false, txt: "Not on a #{@c[:session]} route, nothing to change" }
          raise ActiveRecord::Rollback
        end

        verb = { "join" => "joins", "move" => "moves to" }[@c[:op]]
        txt = "#{@c[:session]} from #{fmt(d)}: #{verb ? "#{verb} #{res[:label]}, #{res[:stop]}" : 'off the route'}"
        SchoolPlanChange.create!(school_plan: tgt, bus_request: @request, from_date: d, rid: @c[:rid], op: @c[:op], text: txt, created_at: Time.current)
        n = SchoolPlanChange.where(school_plan_id: tgt.id).count
        tgt.update!(name: "#{base(tgt.name)} | from #{fmt(d)} | #{n} #{n == 1 ? 'change' : 'changes'}")
        # Riders, times and fill moved: the plan's Summary is worked out again, as Plans::Edit does.
        touched.uniq.each { |p| p.update!(summary: Plans.summary(p.reload, p.unassigned)) if p.summary }
        out = { ok: true, txt:, impact: res[:impact] || [], plans: touched.uniq, bus: res[:bus], routes: changed(cur, tgt), later: later & touched }
      end
      if out[:ok]
        Plans.resync(*out[:plans])
        Steps.clear(*out[:plans]) # a change written from a request is not undone in Route Plans (V8-F1)
      end
      out
    end

    private

    def fmt(d) = Company.date_text(d)
    # Also strips the older "·" form of names already saved.
    def base(name) = name.split(/ [|·] from /).first

    # The plan in use from the date: a copy with its routes, stops, riders, vehicles and prices, and what is booked on its routes from
    # then on (CarryRoute); the original ends the day before.
    def split(cur, d)
      copy = cur.dup
      copy.assign_attributes(effective_from: d, effective_to: cur.effective_to, adopted_at: Time.current)
      copy.save!
      cur.update!(effective_to: d - 1)
      Occurrences::Sync.lock!(routes: cur.routes)
      cur.routes.each do |r|
        nr = r.dup
        nr.plan = copy
        nr.save!
        r.vehicle_changes.each { nr.vehicle_changes.create!(it.attributes.except("id", "school_route_id", "created_at", "updated_at")) }
        r.prices.each { nr.prices.create!(it.attributes.except("id", "school_route_id", "created_at", "updated_at")) }
        r.stops.each do |s|
          ns = s.dup
          ns.route = nr
          ns.save!
          s.riders.each { SchoolRouteRider.create!(school_route: nr, stop: ns, rid: it.rid) }
        end
        CarryRoute.call(r, nr, d)
      end
      copy.routes.reset
      copy
    end

    # The child on the picked route when it can take them, else on the best one; nil when no route can.
    def put(plan, place: nil)
      now = RouteFit::Routes.new(@school).shape(SchoolPlan.find(plan.id), @c[:session], [ @c[:from], plan.effective_from ].max, except: @request) or return
      picked = now[:routes].find { |r| @number && plan.routes.any? { it.id == r[:id] && it.number == @number } }&.dig(:id)
      input = { session: @c[:session], op: @c[:op], rid: @c[:rid], home: @c[:home], stop_name: @c[:stop_name], school: now[:school], p: now[:p], routes: now[:routes] }
      answer = RouteFit::MoveCheck.call(**input, at: place && picked ? { picked => place } : {}, road: RouteFit::Road.for(input))
      x = answer[:list].find { it[:id] == picked && it[:ok] } || answer[:list].find { it[:id] == answer[:best] } or return

      keep_bases(plan, @c[:from], x[:id]) if @bases.empty?
      remove(plan)
      write(SchoolRoute.find(x[:id]), x)
      { kind: x[:joins_stop] ? "fits" : "new", bus: x, label: x[:label], stop: x[:joins_stop] ? x[:stop] : @c[:stop_name].presence || "a new stop at the child’s block", impact: impact(x, answer) }
    end

    # The routes the change touches, as the people on them know them: the child's own and the one they go to. The first plan
    # written (from the date) only; the copy of a split plan is still the plan before it.
    def keep_bases(plan, date, *ids)
      ids |= SchoolRouteRider.where(school_route_id: plan.routes.map(&:id), rid: @c[:rid]).distinct.pluck(:school_route_id)
      @bases = SchoolRoute.where(id: ids).includes(plan: :school).to_h { [ it.id, RouteChanges::Shape.of_route(it, date) ] }
    end

    def changed(cur, tgt)
      before = cur.routes.to_h { [ it.number, it.id ] } unless tgt == cur
      numbers = tgt.routes.to_h { [ it.id, it.number ] }
      @bases.map { |id, base| Changed.new(id:, old_id: before&.dig(numbers[id]), base:) }
    end

    def impact(x, answer)
      n = x[:riders_changed]
      [ n.zero? ? "No one else changes" : "#{n} #{n == 1 ? 'student' : 'students'} up to #{x[:largest_change]} min different",
        ("Times are a straight-line estimate: the road service gave no road time" if answer[:straight_line_legs].positive? && !x[:joins_stop]) ].compact
    end

    def remove(plan)
      rows = SchoolRouteRider.where(school_route_id: plan.routes.map(&:id), rid: @c[:rid]).includes(:stop, :school_route).to_a
      return false if rows.empty?

      rows.each do |row|
        row.destroy!
        left = on_stop(row.stop)
        left.zero? ? row.stop.destroy! : row.stop.update!(riders_count: left)
        count(row.school_route)
      end
      true
    end

    def on_stop(stop) = SchoolRouteRider.where(school_route_stop_id: stop.id).count
    def count(route) = route.update!(riders_count: SchoolRouteRider.where(school_route: route).count)

    # The route as the answer shows it: the child on the stop, and only the times that change.
    def write(route, x)
      x[:joins_stop] ? join(route, x) : insert(route, x)
      x[:rows].each do |z|
        route.stops.find(z[:id]).update!(scheduled_time: z[:now]) if z[:id] && z[:now] && z[:now] != z[:was]
      end
      route.start_time = x[:start] if x[:start] != x[:start_was]
      route.end_time = x[:end] if x[:end] != x[:end_was]
      route.span_seconds = (route.end_time - route.start_time) * 60 if route.changed? && route.span_seconds
      route.save!
      count(route)
    end

    def join(route, x)
      stop = route.stops.find(x[:rows].find { it[:tag] == "join" }[:id])
      SchoolRouteRider.create!(school_route: route, stop:, rid: @c[:rid])
      stop.update!(riders_count: on_stop(stop))
    end

    # The new stop goes right before the stop that follows it in the answer, else after the last one.
    def insert(route, x)
      order = x[:rows].reject { it[:tag] == "gone" }
      after = order[x[:place] + 1]&.dig(:id)
      last = order[x[:place] - 1][:id] if after.nil? && x[:place].positive?
      stops = route.stops.to_a
      at = after ? stops.index { it.id == after } : last ? stops.index { it.id == last } + 1 : 0
      stops.each_with_index { |s, i| s.update!(position: i < at ? i : i + 1) }
      name = @c[:stop_name].presence || "New stop at #{(postal = @c[:home][:postal].to_s).present? ? "S#{postal}" : 'the child’s block'}"
      stop = route.stops.create!(name:, position: at, lat: @c[:home][:ll][0], lng: @c[:home][:ll][1], scheduled_time: x[:tm], dwell_seconds: 40, riders_count: 1)
      SchoolRouteRider.create!(school_route: route, stop:, rid: @c[:rid])
    end
  end
end
