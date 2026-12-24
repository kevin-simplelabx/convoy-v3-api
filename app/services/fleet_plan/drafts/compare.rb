# Compare with Live (and the Apply dialog): every move (Live bus > draft bus) with its revenue a month, who must approve it (and
# whether the user can), the notice rule if it were written now, and whether it goes to an operator bus (Pay [plate]'s operator
# per run, with the pay already agreed / the trip's budget to pre-fill); the driver changes (incl. a bus left with none); revenue
# a month gained or lost per bus; the warnings Apply asks to confirm (clashes, unassigned trips) and the counts.
module FleetPlan
  module Drafts
    class Compare < ApplicationService
      def initialize(draft:, user:, now: Time.current)
        @draft = draft
        @user = user
        @now = now
      end

      def call
        @items = Drafts.live(@draft, money: true)
        state = DraftState.new(@draft, @items)
        changes = state.changes
        drivers = state.driver_changes(Home.default_drivers(Vehicle.kept.own.to_a, @draft.effective_from).transform_values(&:id))
        state.place!
        load_names(changes, drivers)
        kinds = FleetPlan.approver_kinds(@user)
        moves = changes.map { move(it, kinds) }
        { draft_id: @draft.id, effective_from: @draft.effective_from, moves:, drivers: drivers.map { driver(it) }, buses: buses(changes),
          warnings: warnings, counts: counts(moves, drivers), **send_later(moves) }
      end

      private

      # The Apply dialog's Send Later hours, up to the earliest change that asks.
      def send_later(moves)
        first = moves.filter_map { it[:notice][:first_run_at] if it[:you_approve] && it[:notice][:window] == "ask" }.min
        return { send_later_default: nil, send_hours: [] } unless first

        { send_later_default: BusChangeNotices.send_later(@now, first), send_hours: BusChangeNotices.send_hours(@now, first) }
      end

      def load_names(changes, drivers)
        ids = changes.flat_map { [ it.from, it.to ] } + drivers.map(&:vehicle_id)
        @vehicles = Vehicle.includes(:operator).where(id: ids.compact.uniq).index_by(&:id)
        @drivers = Driver.where(id: drivers.flat_map { [ it.from, it.to ] }.compact.uniq).index_by(&:id)
      end

      def move(change, kinds)
        item = change.item
        to = @vehicles[change.to]
        approval = FleetPlan.approval_kind(item)
        operator_bus = !!(to && !to.own?)
        { key: item.key, source: item.source, title: item.title, kind: item.kind, kind_name: item.kind_name,
          trip_id: item.trip&.id, school_route_id: item.route&.id, start_hm: Clock.hm(item.start), end_hm: Clock.hm(item.finish),
          from: vehicle(change.from), to: vehicle(change.to), revenue_month: item.month&.dig(:revenue),
          approval:, you_approve: kinds.include?(approval), notice: notice(item, change),
          operator_pay: operator_bus && item.trip ? pay_hint(item.trip, to) : nil }
      end

      def vehicle(id)
        v = id && @vehicles[id]
        v && { id: v.id, plate: v.plate, ownership: v.own? ? "own" : "operator", operator: v.operator&.name }
      end

      # The V4-E1 rule if the change were written now (first changed run = the item on the draft's date).
      def notice(item, change)
        applies = item.trip ? BusChangeNotices.applies?(item.trip, change.from, change.to) : change.to.present?
        return { window: "none" } unless applies && item.row.starts_at

        hours = BusChangeNotices.hours_until(item.row.starts_at, @now)
        who = BusChangeNotices.audience(trip: item.trip, school_route: item.route)
        { window: BusChangeNotices.rule(hours), hours: hours.round(2), first_run_at: item.row.starts_at, audience: who, audience_text: BusChangeNotices.audience_text(who) }
      end

      # Pre-fill for Pay [plate]'s operator per run: the pay already agreed with that operator on the trip, else the trip's budget.
      def pay_hint(trip, to)
        agreed = Assignments.agreed_pay(trip, to.operator_id)
        { agreed: agreed && { amount: agreed.first, basis: agreed.last }, budget: Assignments.budget(trip) }
      end

      def driver(change)
        v = Vehicle.find(change.vehicle_id)
        { vehicle: { id: v.id, plate: v.plate }, from: person(change.from), to: person(change.to), implied: change.implied }
      end

      def person(id) = (d = id && @drivers[id]) ? { id: d.id, name: d.name } : nil

      def buses(changes)
        totals = Hash.new(0.to_d)
        changes.each do |c|
          amount = c.item.month&.dig(:revenue).to_d
          totals[c.from] -= amount if c.from
          totals[c.to] += amount if c.to
        end
        totals.reject { |_, v| v.abs < 0.005 }.map { |id, v| { vehicle: vehicle(id), revenue_change: v.round(2) } }
      end

      # On the draft's placement: a bus on two items at once, and items left on Unassigned.
      def warnings
        clashes = @items.select(&:vehicle_id).group_by(&:vehicle_id).flat_map do |vehicle_id, list|
          list.sort_by(&:start).combination(2).select { |a, b| a.finish > b.start }.map do |a, b|
            { vehicle: { id: vehicle_id, plate: (@vehicles[vehicle_id] ||= Vehicle.find(vehicle_id)).plate }, keys: [ a.key, b.key ], titles: [ a.title, b.title ] }
          end
        end
        unassigned = @items.reject(&:vehicle_id).map { { key: it.key, title: it.title } }
        { clashes:, unassigned:, confirm: clashes.any? || unassigned.any? }
      end

      def counts(moves, drivers)
        now = moves.count { it[:you_approve] }
        { changes: moves.size, written_now: now, waiting: moves.size - now, drivers: drivers.size,
          notices: moves.select { it[:you_approve] }.map { it[:notice][:window] }.tally.slice("soon", "ask", "opt") }
      end
    end
  end
end
