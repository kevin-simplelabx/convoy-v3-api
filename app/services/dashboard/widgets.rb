# The figures of the Dashboard widgets for a period (today, d7, d30, month = month to date, last_month), each compared
# with the period before (same day last week; the 7 / 30 days before; the same days last month; the month before).
# Widgets that look at "now" or ahead say so in `note`. Widgets without a data source yet answer available: false.
# Only the cards of the view (Dashboard::View: the user's role, or View As a role) are answered; a card the viewer may
# not see answers { locked: true } and its figures are never worked out (V7-C2, Q16).
module Dashboard
  class Widgets
    PERIODS = %w[today d7 d30 month last_month].freeze
    HOURS_A_DAY = 12
    UNAVAILABLE = { "noshow" => "No-shows are not recorded yet" }.freeze

    def initialize(user:, period: "today", now: Time.current, view: nil)
      @user = user
      @view = view || View.new(user)
      @period = PERIODS.include?(period) ? period : "today"
      @now = now
      @today = now.to_date
      @company = ActsAsTenant.current_tenant
      @from, @to, @prev_from, @prev_to, @compare = range
    end

    def call(keys = nil)
      shown = @view.keys
      list = Array(keys).presence ? shown & Array(keys).map(&:to_s) : shown
      { role: { id: @view.role, name: @view.role_name, as: @view.as? }, period: { key: @period, from: @from, to: @to, compare: @compare },
        widgets: list.index_with { |k| figures(k) } }
    end

    def figures(key)
      return { locked: true } unless @view.figures?(key)
      return { available: false, reason: UNAVAILABLE[key] } if UNAVAILABLE[key]

      { available: true }.merge(send(key))
    end

    private

    def range
      case @period
      when "d7" then [ @today - 6, @today, @today - 13, @today - 7, "the 7 days before" ]
      when "d30" then [ @today - 29, @today, @today - 59, @today - 30, "the 30 days before" ]
      when "month"
        start = @today.beginning_of_month
        [ start, @today, start.prev_month, [ start.prev_month + (@today.day - 1), start - 1 ].min, "the same days last month" ]
      when "last_month"
        start = @today.prev_month.beginning_of_month
        [ start, start.end_of_month, start.prev_month, start - 1, "the month before" ]
      else [ @today, @today, @today - 7, @today - 7, "same day last week" ]
      end
    end

    def runs(from = @from, to = @to) = TripOccurrence.visible.between(from, to)
    # Runs that earn and are timed: no Dry Runs (V4-D1; the driver picks a dry run's time and it has no price).
    def paid_runs(from = @from, to = @to) = runs(from, to).without_dry_runs
    def allowance = @company.on_time_minutes
    def change(now, before) = now.nil? || before.nil? ? nil : (now - before).round(1)
    def pct(part, whole) = whole.positive? ? (part * 100.0 / whole).round(1) : nil

    # Runs that ran with a known lateness: on time when no stop was later than the company's allowance.
    def punctuality(from, to)
      known = paid_runs(from, to).where(status: "completed").where.not(max_delay_minutes: nil)
      total = known.count
      on_time = known.where(max_delay_minutes: ..allowance).count
      { total:, on_time:, pct: pct(on_time, total) }
    end

    # ---- Operations -------------------------------------------------------------------------------------------------

    def otp
      now = punctuality(@from, @to)
      before = punctuality(@prev_from, @prev_to)
      series = (@from..@to).map { |d| { date: d, pct: punctuality(d, d)[:pct] } }
      { value: now[:pct], runs: now[:total], on_time: now[:on_time], change: change(now[:pct], before[:pct]), allowance:, series: }
    end

    def late
      list = paid_runs.where(status: "completed").where("max_delay_minutes > ?", allowance).includes(:client, :vehicle).order(max_delay_minutes: :desc).limit(7)
      skipped = OccurrenceStopEvent.where(occurrence_date: @from..@to, skipped: true).count
      late_by_day = paid_runs.where(status: "completed").where("max_delay_minutes > ?", allowance).group(:date).count
      missed_by_day = OccurrenceStopEvent.where(occurrence_date: @from..@to, skipped: true).group(:occurrence_date).count
      { count: paid_runs.where(status: "completed").where("max_delay_minutes > ?", allowance).count, missed_pickups: skipped,
        series: (@from..@to).map { |d| { date: d, count: late_by_day[d].to_i + missed_by_day[d].to_i } },
        list: list.map { |o| { occurrence_id: o.id, date: o.date, trip_label: o.trip_label, client: o.client&.name, plate: o.vehicle&.plate, driver: o.driver_name, late_minutes: o.max_delay_minutes } } }
    end

    # Runs of the period: done / running now / still to run, the busiest day, by client and a count a day.
    def today
      counts = runs.group(:status).count
      before = runs(@prev_from, @prev_to).count
      total = counts.values.sum
      running = runs.where(status: "scheduled").where.not(started_at: nil).count
      by_day = runs.group(:date).count
      busiest = by_day.max_by { |d, n| [ n, d ] }
      by_client = runs.where.not(client_id: nil).group(:client_id).count
      names = Client.where(id: by_client.keys).pluck(:id, :name).to_h
      { total:, completed: counts["completed"].to_i, scheduled: counts["scheduled"].to_i, missed: counts["missed"].to_i, cancelled: counts["cancelled"].to_i, change: total - before,
        running:, still_to_run: counts["scheduled"].to_i - running, average_a_day: (total.to_f / ((@to - @from).to_i + 1)).round,
        busiest: busiest && { date: busiest[0], count: busiest[1] },
        by_client: by_client.map { |id, n| { client_id: id, name: names[id], runs: n } }.sort_by { -it[:runs] },
        series: (@from..@to).map { |d| { date: d, count: by_day[d].to_i } } }
    end

    # Runs in the next 7 days with no bus, or an own bus with no driver (an operator's bus brings its driver).
    def unas
      ahead = TripOccurrence.scheduled.between(@today, @today + 6).where("ends_at > ?", @now)
      scope = ahead.where(vehicle_id: nil).or(ahead.where(driver_id: nil, vehicle_id: Vehicle.own.select(:id)))
      { count: scope.count, note: "In the next 7 days. This does not follow the period",
        list: scope.includes(:client, :trip, school_route: :plan).chronological.limit(5).map do |o|
          { occurrence_id: o.id, date: o.date, start_time: Clock.hm(o.start_time), trip_label: o.trip_label, title: o.decorate.title, client: o.client&.name,
            missing: o.vehicle_id.nil? ? (o.driver_id.nil? ? "both" : "bus") : "driver" }
        end }
    end

    # Open Ops Control Alerts: trips flagged now (live, the period does not change it), most severe first.
    def alerts
      flagged = OpsControl::Sync.call(now: @now).select { it.severity.positive? }.sort_by { [ -it.severity, it.first_pickup_at ] }
      { count: flagged.size, action: flagged.count { it.severity == 2 }, at_risk: flagged.count { it.severity == 1 },
        note: "Live, so the period does not change it", period: alert_period,
        list: flagged.first(5).map do |c|
          { occurrence_id: c.occ.id, plate: c.occ.vehicle&.plate, title: c.occ.decorate.title, message: c.hits.first.message,
            severity: c.severity }
        end }
    end

    # Ops Control alerts raised in the period: how many, escalated, and the average time to acknowledge.
    def alert_period
      raised = OpsAlert.where(raised_at: @from.beginning_of_day..@to.end_of_day)
      ack = raised.where.not(acknowledged_at: nil).average(Arel.sql("EXTRACT(EPOCH FROM acknowledged_at - raised_at)"))
      { raised: raised.count, escalated: raised.where.not(escalated_at: nil).count, avg_ack_seconds: ack&.round }
    end

    def compl
      scope = runs.where.not(issue_raised_at: nil)
      { count: scope.count, change: scope.count - runs(@prev_from, @prev_to).where.not(issue_raised_at: nil).count,
        list: scope.order(issue_raised_at: :desc).limit(5).map { |o| { occurrence_id: o.id, date: o.date, trip_label: o.trip_label, reason: o.issue_reason } } }
    end

    # ---- Fleet and People -------------------------------------------------------------------------------------------

    # Hours on runs against hours available (12 a day per own vehicle).
    def util
      vehicles = Vehicle.kept.own.count
      now = utilisation(@from, @to, vehicles)
      { value: now, change: change(now, utilisation(@prev_from, @prev_to, vehicles)), vehicles:, hours_a_day: HOURS_A_DAY,
        series: (@from..@to).map { |d| { date: d, pct: utilisation(d, d, vehicles) } } }
    end

    def utilisation(from, to, vehicles)
      minutes = runs(from, to).where(vehicle_id: Vehicle.kept.own.select(:id)).where.not(status: "cancelled").sum("end_time - start_time")
      available = vehicles * HOURS_A_DAY * 60 * ((to - from).to_i + 1)
      pct(minutes, available)
    end

    def off
      repairs = MaintenanceVisit.scheduled.where(date: @today).includes(:vehicle)
      down = Replacement.where(kind: "veh").where("starts_on <= :d AND ends_on >= :d", d: @today).includes(:original_vehicle)
      # kind: the maintenance kind (Repair, Inspection…) or "Replaced"; back_on: the day it is expected back.
      list = repairs.map { |v| { vehicle_id: v.vehicle_id, plate: v.vehicle.plate, reason: "Maintenance: #{v.work_to_do || v.kind}", kind: v.kind_name, back_on: @today + 1 } } +
             down.map { |r| { vehicle_id: r.original_vehicle_id, plate: r.original_vehicle.plate, reason: "Vehicle down, replaced", kind: "Replaced", back_on: r.ends_on + 1 } }
      { count: list.uniq { |x| x[:vehicle_id] }.size, list: list.uniq { |x| x[:vehicle_id] }, note: "Shows today, so the period does not change it" }
    end

    def docs
      limit = @today + 60
      vehicles = Vehicle.kept.own.to_a
      list = vehicles.flat_map do |v|
        [ [ "COE", v.coe_expires_on ], [ "Road Tax", v.road_tax_expires_on ] ].filter_map do |kind, date|
          { vehicle_id: v.id, plate: v.plate, document: kind, expires_on: date } if date && date <= limit
        end
      end
      VehicleInsurancePolicy.where(vehicle_id: vehicles.map(&:id), ends_on: ..limit).includes(:vehicle).find_each do |p|
        next if VehicleInsurancePolicy.where(vehicle_id: p.vehicle_id).where("starts_on > ?", p.ends_on).exists?

        list << { vehicle_id: p.vehicle_id, plate: p.vehicle.plate, document: "Insurance", expires_on: p.ends_on }
      end
      list.sort_by! { |x| x[:expires_on] }
      { count: list.size, expired: list.count { |x| x[:expires_on] < @today }, list: list.first(8), note: "Looks ahead 60 days, so the period does not change it" }
    end

    def duty
      active = Driver.kept.active.count
      driving = TripOccurrence.visible.on(@today).where.not(driver_id: nil).where.not(status: "cancelled").distinct.count(:driver_id)
      on_bus = VehicleDriverSchedule.current_on(@today).where.not(driver_id: nil).distinct.count(:driver_id)
      { active:, driving_today: driving, without_bus: [ active - on_bus, 0 ].max, pending_invites: Driver.kept.where(status: "pending").count,
        note: "Shows today, so the period does not change it" }
    end

    # ---- Money ------------------------------------------------------------------------------------------------------

    def rev
      now = paid_runs.where.not(status: "cancelled").sum(:price)
      before = paid_runs(@prev_from, @prev_to).where.not(status: "cancelled").sum(:price)
      { value: now, change: (now - before).round(2), change_pct: before.positive? ? ((now - before) * 100 / before).round(1) : nil,
        series: paid_runs.where.not(status: "cancelled").group(:date).sum(:price).sort.map { |d, v| { date: d, amount: v } },
        month: (fleet_month.then { { revenue: it[:revenue], cost: it[:cost], profit: it[:profit] } } if @view.figures?("profit")) }
    end

    def fleet_month = @fleet_month ||= Finance::VehicleReport.new(period: "month", month: @today).fleet

    # This month's fleet profit, the change on last month, the year to date (chart months of this year) and by vehicle.
    def profit
      fleet = fleet_month
      last = fleet[:chart][-2]
      ytd = fleet[:chart].select { it[:month].start_with?(@today.year.to_s) }.sum(0.to_d) { it[:profit] }
      { revenue: fleet[:revenue], cost: fleet[:cost], profit: fleet[:profit], margin: fleet[:margin], chart: fleet[:chart],
        change: last && (fleet[:profit] - last[:profit]).round(2), ytd:,
        vehicles: fleet[:vehicles].reverse.map { it.slice(:vehicle_id, :plate, :profit) }, note: "This month, so the period does not change it" }
    end

    def topbot
      now = fleet_month[:vehicles]
      before = Finance::VehicleReport.new(period: "month", month: @today.prev_month).fleet[:vehicles].to_h { |v| [ v[:vehicle_id], v[:profit] ] }
      rows = now.map { |v| v.slice(:vehicle_id, :plate, :profit).merge(change: before[v[:vehicle_id]] ? v[:profit] - before[v[:vehicle_id]] : nil) }
      { top: rows.last(5).reverse, bottom: rows.size > 5 ? rows.first(5) : [], note: "This month, so the period does not change it" }
    end

    def opp
      items = OperatorPay::Due.call
      ready = items.select(&:ready)
      unpaid = OperatorPayBatch.includes(batch_operators: %i[lines payments]).to_a.reject { |b| b.status == "paid" }
      nxt = unpaid.min_by(&:pay_date)
      { waiting: ready.sum(0.to_d) { |i| i.amount.to_d }, waiting_items: ready.size, waiting_operators: ready.map(&:operator).uniq.size,
        approved_unpaid: unpaid.sum(0.to_d) { |b| b.total - b.paid }, approved_unpaid_batches: unpaid.size,
        next_pay: nxt && { date: nxt.pay_date, number: nxt.number, amount: nxt.total - nxt.paid }, note: "Current balances, so the period does not change them" }
    end

    # School Bus bills of the schools the user may open (Finance › School Bus Collections), as of today.
    def coll
      kpis = school_money[:kpis].merge(note: "Current balances, so the period does not change them")
      kpis[:by_school] = school_money[:by_school].map { it.slice(:school_id, :name, :bills, :outstanding, :overdue, :overdue_bills) } if school_scope.size > 1
      kpis
    end

    # What each school's issued bills still owe, worked out once for the cards that need it (coll, schs).
    def school_money = @school_money ||= SchoolBills::Company.call(school_scope, today: @today)

    def loans
      month = @today.beginning_of_month
      rows = VehicleFinancial.funded_by_loan.includes(:payments, :vehicle).flat_map do |f|
        f.schedule(@today).rows.select { |r| r.paid_on.nil? && (r.status == "overdue" || r.due_on.beginning_of_month == month) }
         .map { |r| { vehicle_id: f.vehicle_id, plate: f.vehicle.plate, lender: f.lender, due_on: r.due_on, amount: r.amount, overdue: r.status == "overdue" } }
      end.sort_by { |r| r[:due_on] }
      { due: rows.sum(0.to_d) { |r| r[:amount] }, count: rows.size, overdue: rows.count { |r| r[:overdue] },
        overdue_amount: rows.select { |r| r[:overdue] }.sum(0.to_d) { |r| r[:amount] }, list: rows.first(6), note: "This month, so the period does not change it" }
    end

    # ---- New cards of V7-C2 (prototype mixins/dash.js dashCards) -----------------------------------------------------

    OPEN_CANCELLATION = "EXISTS (SELECT 1 FROM booking_cancellations c WHERE c.booking_id = bookings.id AND c.status = 'open')"
    FIRST_DAY = "(SELECT MIN(bd.date) FROM booking_days bd WHERE bd.booking_id = bookings.id)"

    def booking_trips_in(*statuses)
      Booking.sanitize_sql_array([ "EXISTS (SELECT 1 FROM booking_trips bt WHERE bt.booking_id = bookings.id AND bt.status IN (?))", statuses ])
    end

    # Bookings waiting for the office (Ready for Approval, Cancellation Requested), and changed bookings the client still
    # has to acknowledge (same order as Booking#status_label).
    def bkreq
      calm = Booking.where.not(OPEN_CANCELLATION)
      cancelling = Booking.where(OPEN_CANCELLATION)
      ready = calm.where(booking_trips_in("pending")).where.not(booking_trips_in("awaiting_ack", "awaiting_client"))
      waiting = cancelling.or(ready)
      list = waiting.includes(:client).select("bookings.*", "#{FIRST_DAY} AS first_day", "#{OPEN_CANCELLATION} AS cancelling")
                    .order(Arel.sql("first_day ASC NULLS LAST"), :id).limit(12)
      { count: waiting.count, to_approve: ready.count, cancellations: cancelling.count, client_to_acknowledge: calm.where(booking_trips_in("awaiting_ack")).count,
        note: "Waiting now, so the period does not change it",
        list: list.map do |b|
          { booking_id: b.id, number: b.number, customer: b.customer_name, first_day: b[:first_day], kind: b[:cancelling] ? "cancellation" : "approve" }
        end }
    end

    def school_scope = @school_scope ||= Pundit.policy_scope!(@user, School).order(:name).load

    def bus_requests = @bus_requests ||= BusRequests::Alerts.new(school_scope, today: @today).call

    # Bus requests to answer at the schools the user may open, most urgent first (the bell's list, BusRequests::Alerts).
    # With 2 or more schools it also counts them by school.
    def schreq
      items = bus_requests
      out = BusRequests::Alerts.summary(items).slice(:count, :overdue, :to_acknowledge, :answers_due, :changes, :to_end, :text)
                               .merge(note: "Waiting now, so the period does not change it",
                                      list: items.first(12).map { it.slice(:request_id, :academic_year_id, :code, :child_name, :school, :tab, :kind, :what, :text, :tone) })
      if school_scope.size > 1
        out[:by_school] = items.group_by { it.dig(:school, :id) }.map { |_id, list| { school: list.first[:school], count: list.size, overdue: list.count { it[:tone] == "over" } } }
                               .sort_by { [ -it[:count], it[:school][:name] ] }
      end
      out
    end

    # Riders by School (prototype `schs`): the riders active today at each school the user may open, with its routes,
    # routes without a bus, riders on no route, requests to answer and (finance people only) what it still owes.
    # Grouped queries: nothing loads a whole plan. One list per school is in use today (the latest effective).
    def schs
      riders = riders_today
      asked = bus_requests.group_by { it.dig(:school, :id) }.transform_values(&:size)
      owed = Pundit.policy!(@user, School).money_view? ? school_money[:by_school].index_by { it[:school_id] } : {}
      rows = plan_rows.map do |r|
        sid = r[:school][:id]
        r.slice(:school, :routes, :without_bus, :not_on_route).merge(riders: riders[sid] || 0, requests: asked[sid] || 0,
                                                                     owed: owed[sid] && owed[sid].slice(:outstanding, :overdue, :overdue_bills))
      end
      { riders: rows.sum { it[:riders] }, schools: rows.size, routes: rows.sum { it[:routes] }, without_bus: rows.sum { it[:without_bus] },
        not_on_route: rows.sum { it[:not_on_route] }, requests: rows.sum { it[:requests] }, note: "Riders today, so the period does not change it",
        by_school: rows.sort_by { [ -it[:riders], it[:school][:name] ] } }
    end

    # Riders active today per school id, from the list in use today at each school (the latest effective on or before today).
    def riders_today
      ids = school_scope.map(&:id)
      lists = RiderDataset.where(school_id: ids, effective_from: ..@today).select("DISTINCT ON (school_id) id, school_id")
                          .reorder(:school_id, effective_from: :desc, id: :desc).to_a
      by_list = lists.to_h { [ it.school_id, it.id ] }
      SchoolRider.on(@today).where(school_id: ids).where(rider_dataset_id: [ nil ] + by_list.values)
                 .group(:school_id, :rider_dataset_id).count
                 .each_with_object(Hash.new(0)) { |((sid, list), n), h| h[sid] += n if list.nil? || by_list[sid] == list }
    end

    # Route plans in use today at the schools the user may open: routes, routes still without a bus, riders on a route
    # and riders the plan left off a route, by school.
    def schplan
      rows = plan_rows
      { routes: rows.sum { it[:routes] }, without_bus: rows.sum { it[:without_bus] }, not_on_route: rows.sum { it[:not_on_route] },
        schools_without_plan: rows.count { it[:badge] == "no_plan" }, note: "In use today, so the period does not change it",
        by_school: rows.sort_by { [ -it[:without_bus], -it[:routes], it[:school][:name] ] } }
    end

    def plan_rows = @plan_rows ||= build_plan_rows

    def build_plan_rows
      schools = school_scope.to_a
      plans = SchoolPlan.where(school_id: schools.map(&:id)).running_between(@today, @today).pluck(:id, :school_id, :session, :unassigned)
      routes = SchoolRoute.where(school_plan_id: plans.map(&:first)).includes(:vehicle_changes, :replacements).group_by(&:school_plan_id)
      schools.map do |sc|
        mine = plans.select { it[1] == sc.id }
        list = mine.flat_map { routes[it[0]] || [] }
        stats = { routes: list.size, without_bus: list.count { (it.replacement_on(@today)&.vehicle_id || it.regular_vehicle_id(@today)).nil? },
                  riders: list.sum(&:riders_count), not_on_route: mine.sum { |pl| Array(pl[3]).sum { it["n"] || Array(it["riders"]).size } } }
        badge = if mine.empty? then "no_plan"
        elsif stats[:without_bus].positive? then "needs_bus"
        elsif stats[:not_on_route].positive? then "riders_not_on_route"
        else "ready"
        end
        { school: { id: sc.id, name: sc.name }, sessions: mine.map { SchoolPlan::SESSIONS[it[2]] }.uniq, badge: }.merge(stats)
      end
    end

    # Stops sent to the Stop Library that wait to be approved or declined.
    def libreq
      scope = Stop.kept.where(library_status: "pending")
      { count: scope.count, note: "Waiting now, so the period does not change it",
        list: scope.includes(:owner_school, :requested_by).order(:requested_at, :id).limit(12).map do |st|
          { stop_id: st.id, code: st.code, name: st.name, school: st.owner_school&.name, requested_by: st.requested_by&.shown_name, requested_at: st.requested_at }
        end }
    end

    # Workshop visits in the next 30 days, and past visits still open (their invoice is not recorded yet).
    def maint
      visits = MaintenanceVisit.scheduled
      coming = visits.between(@today, @today + 30)
      late = visits.where(date: ...@today)
      row = ->(v) { { visit_id: v.id, vehicle_id: v.vehicle_id, plate: v.vehicle.plate, date: v.date, kind: v.kind_name, workshop: v.workshop&.name,
                      work: v.work_to_do.to_s.lines.first.to_s.strip.first(60).presence } }
      { count: coming.count, to_record: late.count, note: "Looks ahead 30 days, so the period does not change it",
        list: coming.includes(:vehicle, :workshop).order(:date, :start_time).limit(10).map { row.(it).merge(in_days: (it.date - @today).to_i) },
        to_record_list: late.includes(:vehicle, :workshop).order(date: :desc).limit(8).map(&row) }
    end

    # Fuel and energy entries that look wrong and nobody has checked, and what was spent this month.
    def fuel
      to_check = FuelAlert.open.where(tone: "warn")
      { count: to_check.count, spent_this_month: FuelEntry.where(date: @today.beginning_of_month..@today).sum(:cost),
        note: "Waiting now, so the period does not change it",
        list: to_check.includes(:vehicle).order(date: :desc, id: :desc).limit(10).map do |a|
          { alert_id: a.id, vehicle_id: a.vehicle_id, plate: a.vehicle.plate, date: a.date, kind: a.kind, message: a.message }
        end }
    end

    # Drivers on time off or leave in the next 14 days (own and operator drivers, as on the Scheduler).
    def away
      scope = DriverTimeOff.overlapping(@today, @today + 14)
      { count: scope.count, today: scope.where(starts_on: ..@today).count, note: "Looks ahead 14 days, so the period does not change it",
        list: scope.includes(:driver, :operator_driver).order(:starts_on, :id).limit(12).map do |t|
          { time_off_id: t.id, driver_id: t.driver_id, operator_driver_id: t.operator_driver_id, name: t.person&.name, label: t.label,
            starts_on: t.starts_on, ends_on: t.ends_on, away_today: t.starts_on <= @today }
        end }
    end

    # Runs a driver drives for pay in a month (own bus or no bus yet, not cancelled), as HR > Earnings lists them.
    def pay_runs(month)
      TripOccurrence.in_month(month).visible.without_dry_runs.where.not(status: "cancelled").where.not(driver_id: nil)
                    .joins("LEFT JOIN vehicles ON vehicles.id = trip_occurrences.vehicle_id").where(vehicles: { operator_id: nil })
    end

    def held(scope) = scope.where(status: "completed").where.not(issue_raised_at: nil)

    # Last month's driver pay still to confirm (HR > Earnings): drivers with runs and no confirmed month, those with a
    # trip held by an issue first; and trips held so far this month.
    def pay
      month = @today.beginning_of_month.prev_month
      runs = pay_runs(month).group(:driver_id).count
      holds = held(pay_runs(month)).group(:driver_id).count
      pending = runs.keys - DriverPayMonth.where(month:, driver_id: runs.keys).pluck(:driver_id)
      names = Driver.where(id: pending).pluck(:id, :name).to_h
      list = pending.map { |id| { driver_id: id, name: names[id], runs: runs[id], held: holds[id].to_i, status: holds[id] ? "held" : "to_confirm" } }
                 .sort_by { [ it[:status] == "held" ? 0 : 1, it[:name].to_s ] }
      { count: list.size, month: month.strftime("%Y-%m"), held: list.sum { it[:held] }, held_this_month: held(pay_runs(@today)).count,
        note: "Last month, so the period does not change it", list: list.first(12) }
    end

    # Active drivers with no pay scheme of their own (now or from a later date): they are paid on the default scheme,
    # or not at all when there is none.
    def payset
      drivers = Driver.kept.active.order(:name).pluck(:id, :name)
      own = DriverPayScheme.where(driver_id: drivers.map(&:first)).where("ends_on IS NULL OR ends_on >= ?", @today).distinct.pluck(:driver_id).to_set
      none = drivers.reject { own.include?(it[0]) }
      default = PayScheme.kept.find_by(is_default: true)
      plates = VehicleDriverSchedule.current_on(@today).where(driver_id: none.first(12).map(&:first)).includes(:vehicle).to_h { [ it.driver_id, it.vehicle&.plate ] }
      { count: none.size, drivers: drivers.size, default_scheme: default && { id: default.id, name: default.name },
        note: "Now, so the period does not change it",
        list: none.first(12).map { |id, name| { driver_id: id, name:, plate: plates[id] } } }
    end

    # Client invoices: overdue (oldest due first), everything not paid, drafts, and Invoice Log items still to do.
    def cinv
      unpaid = ClientInvoice.where(ClientInvoiceList::ISSUED).where("#{ClientInvoiceList::BALANCE} > 0")
      overdue = unpaid.where(due_on: ...@today)
      sum = ->(scope) { scope.pick(Arel.sql("COUNT(*)"), Arel.sql("COALESCE(SUM(#{ClientInvoiceList::BALANCE}), 0)")) }
      od_n, od_amt = sum.(overdue)
      open_n, open_amt = sum.(unpaid)
      { overdue: od_amt.to_d.round(2), overdue_invoices: od_n, unpaid: open_amt.to_d.round(2), unpaid_invoices: open_n,
        drafts: ClientInvoice.invoice.draft.count, in_log: InvoiceLogItem.open.count, note: "Current balances, so the period does not change them",
        list: overdue.includes(:client).select("client_invoices.*", "#{ClientInvoiceList::BALANCE} AS owed").order(:due_on, :id).limit(10).map do |i|
          { invoice_id: i.id, number: i.number, client: i.bill_to_name.presence || i.client&.name, due_on: i.due_on, balance: i[:owed].to_d.round(2) }
        end }
    end

    # ---- Clients ----------------------------------------------------------------------------------------------------

    # On time by client in the period, and the change in points on the period before.
    def clotp
      @clotp ||= begin
        now = client_punctuality(@from, @to)
        before = client_punctuality(@prev_from, @prev_to)
        names = Client.where(id: now.keys).pluck(:id, :name).to_h
        { target: 95, clients: now.map { |id, (n, p)| { client_id: id, name: names[id], runs: n, on_time: p, change: change(p, before[id]&.last) } }.sort_by { |c| -c[:runs] } }
      end
    end

    def client_punctuality(from, to)
      known = paid_runs(from, to).where(status: "completed").where.not(max_delay_minutes: nil).where.not(client_id: nil)
      on_time = known.where(max_delay_minutes: ..allowance).group(:client_id).count
      known.group(:client_id).count.to_h { |id, n| [ id, [ n, pct(on_time[id].to_i, n) ] ] }
    end

    # Clients below 95 % on time in the period, falling a point or more on the period before, or with overdue invoices.
    def clrisk
      late = clotp[:clients].select { |c| c[:on_time] && (c[:on_time] < 95 || c[:change].to_f <= -1) }
      overdue = ClientInvoice.invoice.issued.where(due_on: ...@today).includes(:client, :payments, :credit_notes).select { |i| i.balance > 0.005 }
                             .group_by(&:client).transform_values { |l| l.sum(&:balance) }
      ids = (late.map { |c| c[:client_id] } + overdue.keys.map(&:id)).uniq
      clients = Client.where(id: ids).index_by(&:id)
      list = ids.map do |id|
        reasons = []
        (c = late.find { |x| x[:client_id] == id }) && reasons << "On time #{c[:on_time]}%#{" (#{format('%+.1f', c[:change])} pts)" if c[:change]}"
        (o = overdue.find { |cl, _| cl.id == id }) && reasons << "S$#{format('%.2f', o[1])} overdue"
        { client_id: id, name: clients[id]&.name, reasons:, on_time: c&.dig(:on_time), change: c&.dig(:change),
          badge: c && c[:on_time] < 95 ? "Below Target" : (c ? "Falling" : "Overdue") }
      end
      { count: list.size, list: }
    end
  end
end
