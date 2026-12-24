# Writes Plan changes into Live from a date (FleetPlan::Apply, and approving a request). The caller holds the transaction and has
# taken the advisory locks (Occurrences::Sync.lock!). Each write carries the draft (fleet_plan_draft_id) so other drafts can say a
# Live change came from Plan.
#   Scheduler trips       Assignments::Create from the date (all trip kinds), one per trip + bus + pay; a move to an operator bus
#                         takes the pay typed at Apply (per run), else the pay already agreed with that operator, else none
#   School Bus routes     the route's regular bus from the date (school_route_vehicle_changes, any school), then Sync
#   default drivers       a VehicleDriverSchedule entry from the date; a driver taken from another bus leaves it with none
#   notices               a Bus Change Notice per trip / route + bus (source plan, V4-E1 rule from now); `deliver!` after the commit
module FleetPlan
  class Write
    Move = Data.define(:item, :from, :to, :pay)

    def initialize(draft:, user:, effective_from:, notice: nil, send_at: nil, notice_soon: nil, default_notice: nil,
                   notify_now: false, now: Time.current)
      @draft = draft
      @user = user
      @from = effective_from
      @notice_choice = notice
      @send_at = send_at
      @notice_soon = notice_soon
      @default_notice = default_notice
      @notify_now = notify_now
      @now = now
      @notices = []
    end

    def moves(list)
      trips, routes = list.partition { it.item.trip }
      trips.group_by { [ it.item.trip, it.from, it.to, it.pay ] }.each { |(trip, from, to, pay), group| trip_move(trip, from, to, pay, group) }
      routes.each { route_move(it) }
    end

    # [DraftState::DriverChange]; implied ones (a bus left with no driver) are written by the explicit change that caused them.
    def drivers(changes)
      explicit = changes.reject(&:implied)
      vehicles = Vehicle.where(id: explicit.map(&:vehicle_id)).index_by(&:id)
      explicit.each { schedule(vehicles.fetch(it.vehicle_id), it.to) }
      taken = explicit.filter_map(&:to)
      return if taken.empty?

      VehicleDriverSchedule.current_on(@from).where(driver_id: taken).where.not(vehicle_id: explicit.map(&:vehicle_id)).includes(:vehicle).each do
        schedule(it.vehicle, nil)
      end
    end

    # After the commit: notices sent now (Send Now / Notify Now), one message per person. Returns { sent:, pending:, not_sent: }
    # (pending = Send Later and Keep Pending).
    def deliver!
      ids = @notices.filter_map { |n, deliver| n.id if deliver }
      delivered = BusChangeNotices::Deliver.call(ids:, as: "sent", user: @user).index_by(&:id)
      counts = @notices.map { |n, _| (delivered[n.id] || n).status }.tally
      { sent: counts["sent"].to_i, pending: counts["pending"].to_i, not_sent: counts["not_sent"].to_i }
    end

    private

    def trip_move(trip, from_id, to_id, pay, group)
      to = to_id && Vehicle.find(to_id)
      agreed = to && !to.own? && pay.nil? ? Assignments.agreed_pay(trip, to.operator_id) : nil
      Assignments::Create.call(
        trip:, effective_from: [ @from, trip.starts_on ].max, slots: group.map { [ it.item.row.trip_run_id, it.item.slot_no ] }, user: @user,
        assignee: to.nil? ? "none" : (to.own? ? "own" : "operator"), operator: to&.operator, vehicle: to,
        pay_amount: pay || agreed&.first, pay_basis: pay ? "run" : (agreed&.last || "run"), fleet_plan_draft: @draft
      )
      runs = first_runs(TripOccurrence.where(trip_id: trip.id), group)
      notice(trip:, from: from_id, to:, runs:, item: group.map(&:item).min_by(&:start))
    end

    def route_move(move)
      route = move.item.route
      to = move.to && Vehicle.find(move.to)
      route.vehicle_changes.find_or_initialize_by(effective_from: @from).update!(vehicle: to, created_by: @user, fleet_plan_draft: @draft)
      Occurrences::Sync.call(routes: [ route ], from: [ @from, Date.current ].max)
      notice(school_route: route, from: move.from, to:, runs: first_runs(TripOccurrence.where(school_route_id: route.id), [ move ]), item: move.item)
    end

    # The stored runs of the moved slots on the first date from the effective date on that has one not yet started (part 1,
    # not cancelled / removed / skipped). Empty past the 120-day horizon.
    def first_runs(scope, moves)
      keys = moves.map { [ it.item.row.trip_run_id, it.item.slot_no ] }
      runs = scope.where(date: @from.., part: 1, trip_run_id: keys.map(&:first).uniq, slot_no: keys.map(&:last).uniq)
                  .where.not(status: %w[cancelled removed skipped]).where(starts_at: @now..)
                  .order(:date, :starts_at).limit(500).to_a.select { keys.include?([ it.trip_run_id, it.slot_no ]) }
      first = runs.first
      first ? runs.select { it.date == first.date } : []
    end

    def notice(from:, to:, runs:, item:, trip: nil, school_route: nil)
      creator = BusChangeNotices::Create.new(
        trip:, school_route:, members: runs, from_vehicle: from && Vehicle.find(from), to_vehicle: to, scope: "later", user: @user,
        choice: @notice_choice, send_at: @send_at, soon: @notice_soon,
        default: @default_notice, notify_now: @notify_now, source: "plan", draft: @draft, now: @now,
        first_run: { at: item.row.starts_at, date: item.row.date, start_time: item.row.start_time }
      )
      n = creator.call
      @notices << [ n, creator.deliver? ] if n
    end

    def schedule(vehicle, driver_id)
      entry = vehicle.driver_schedules.find_or_initialize_by(starts_on: @from, start_time: 0)
      entry.update!(driver_id:, created_by: @user)
    end
  end
end
