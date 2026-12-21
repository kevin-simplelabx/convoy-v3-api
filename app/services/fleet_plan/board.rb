# Plan's board for a day (V4-F2, Live; a draft over Live, V4-F3): an Unassigned column, then the columns of the buses that show,
# the cards (fixed items, plus the day's one-off trips faded when asked), the gaps between trips on a bus, the legs to and from
# where the bus parks, and each bus's month in parts (the FE adds up the parts its "Costs to count" ticks).
# Which buses show: every own bus; an operator's bus only when it carries a fixed item that is not a School Bus route
# (show_sb_operator: also those that only run School Bus routes; how many are hidden is in `hidden_sb_operator_count`).
# Roads: one Roads.matrix over the cards' first pick-ups / last drop-offs and the parking places, one Roads.legs for the legs
# inside trips (trip km).
# Shared fixed costs (V5-C1): each cost a month ÷ the own buses with at least one fixed (not one-off) card that day, added to each
# running own bus's break-even; `breakdown` lists the lines in three groups (direct, shared, variable) that add up to it.
# Unconfirmed trips (V5-C2, FleetPlan::Unconfirmed) are added after the draft is placed: on Live and every draft alike, key
# "p|<id>", `kind` unconfirmed; they count in the bus's money, clashes and the shared-cost divisor (no km: no pins).
# A draft (draft:) is shown on its date: each item on the draft's bus (`moved`, `live_vehicle`), the draft's default drivers (a
# driver taken from another bus leaves it with none) and `draft` (counts incl. Live changed since the draft). Cards carry
# `waiting` when a Plan request about them is pending.
#   FleetPlan::Board.call(date:, one_off: false, show_sb_operator: false, draft: nil) → Hash (the `data` of GET /fleet_plan/board)
module FleetPlan
  class Board < ApplicationService
    def initialize(date:, one_off: false, show_sb_operator: false, draft: nil, today: Date.current)
      @draft = draft
      @date = draft ? draft.effective_from : date
      @month = @date.beginning_of_month
      @one_off = one_off
      @show_sb_operator = show_sb_operator
      @today = today
    end

    def call
      @config = FleetPlanSetting.current.config
      @items = Live.call(date: @date, one_off: @one_off)
      place_draft!
      @items += Unconfirmed.items(@date)
      columns!
      @drivers = drivers
      @homes = Home.many(@own_buses, @date, drivers: @drivers)
      @roads = road_book
      @clash_keys = Set.new
      @trip_km = @items.to_h { [ it.key, Rules.trip_km(it.points, roads: @roads) ] }
      cols = @columns.map { column(it) }
      cards = @items.select { shown?(it) }.map { card(it) }
      { date: @date, month: @month, beyond_horizon: @date > Occurrences::Sync.horizon, one_off: @one_off, show_sb_operator: @show_sb_operator,
        hidden_sb_operator_count: @hidden_sb_operator_count, draft: draft_json, columns: cols, cards:, totals: totals(cols, cards) }
    end

    private

    # ---- a draft over Live

    def place_draft!
      @state = @draft && DraftState.new(@draft, @items)
      @since_count = @state&.since_count
      @changes_count = @state&.changes&.size
      @state&.place!
      @waiting = FleetPlanRequest.pending.where(item_key: @items.map(&:key)).index_by(&:item_key)
    end

    # The default driver of each own bus on the date, with the draft's changes.
    def drivers
      live = Home.default_drivers(@own_buses, @date)
      return live unless @state

      @driver_changes = @state.driver_changes(live.transform_values(&:id))
      ids = @state.drivers(live.transform_values(&:id))
      people = live.values.index_by(&:id).merge(Driver.includes(:kyc_profile).where(id: ids.values.compact - live.values.map(&:id)).index_by(&:id))
      ids.transform_values { people[it] }.compact
    end

    def draft_json
      return unless @draft

      { id: @draft.id, name: @draft.name, effective_from: @draft.effective_from, note: @draft.note, status: @draft.status, lock_version: @draft.lock_version,
        changes_count: @changes_count, driver_changes_count: @driver_changes.size, live_changed_count: @since_count }
    end

    # ---- columns

    def columns!
      fixed = @items.reject(&:one_off)
      used = fixed.select(&:vehicle_id).group_by(&:vehicle_id).transform_values { |l| l.any? { !it.school_route? } ? :trips : :school_bus }
      ids = used.keys + @items.filter_map(&:vehicle_id) + @items.filter_map(&:today_vehicle_id) + @items.filter_map(&:live_vehicle_id)
      vehicles = Vehicle.kept.or(Vehicle.where(id: ids.uniq)).includes(:operator, :plan_goal, :rental, :vehicle_team).to_a
      @vehicles = vehicles.index_by(&:id)
      operators = vehicles.reject(&:own?)
      @hidden_sb_operator_count = operators.count { used[it.id] == :school_bus }
      @own_buses = vehicles.select { it.own? && (it.kept? || used[it.id]) }
                           .sort_by { [ it.plan_goal&.position || Float::INFINITY, it.plate ] }
      shown_ops = operators.select { used[it.id] == :trips || (@show_sb_operator && used[it.id]) }.sort_by(&:plate)
      @columns = [ nil, *@own_buses, *shown_ops ]
      @shown_ids = @columns.compact.to_set(&:id)
      @by_vehicle = @items.select { shown?(it) }.group_by(&:vehicle_id)
      @shared_over = @own_buses.count { |b| @by_vehicle[b.id]&.any? { !it.one_off } }
    end

    def shown?(item) = item.vehicle_id.nil? || @shown_ids.include?(item.vehicle_id)

    def road_book
      cards = @items.select { shown?(it) }
      ends = cards.flat_map { [ it.points.compact.first, it.points.compact.last ] }
      homes = @homes.values.compact.filter_map(&:point)
      inside = cards.flat_map { it.points.compact.each_cons(2).to_a }
      RoadBook.new(ends + homes, pairs: inside)
    end

    def rule_item(item)
      pts = item.points.compact
      { key: item.key, start: item.start, end: item.finish, from: pts.first, to: pts.last, pax: seats_needed(item) }
    end

    def column(vehicle)
      list = (@by_vehicle[vehicle&.id] || []).sort_by { [ it.start, it.finish ] }
      real = list.reject(&:one_off)
      return { id: nil, unassigned: true, card_keys: list.map(&:key) } if vehicle.nil?

      day = Rules.day(real.map { rule_item(it) }, roads: @roads)
      @clash_keys.merge(day[:clashes].flatten)
      home = @homes[vehicle.id]
      ends = home&.pinned? && real.any? ? Rules.ends(home.point, real.map { rule_item(it) }, roads: @roads) : nil
      vehicle_info(vehicle).merge(
        card_keys: list.map(&:key), idle: real.empty?, home: home && place_json(home), legs: ends && legs_json(ends),
        gaps: day[:list].filter_map { |o| o[:gap] && gap_json(o, day[:list]) }, clashes: day[:clashes],
        **money(vehicle, real, day, ends)
      ).tap { it[:below_break_even] = it.dig(:money, :goals, :band) == "below" }
    end

    def vehicle_info(v)
      driver = @drivers[v.id]
      { id: v.id, unassigned: false, plate: v.plate, seats: v.seats, **FleetPlan.filter_fields(v), make: v.make, model: v.model,
        ownership: v.own? ? "own" : "operator", rental: v.rented?, archived: v.discarded?,
        operator: v.operator && { id: v.operator.id, name: v.operator.name }, driver: driver && { id: driver.id, name: driver.name },
        driver_changed: !!@driver_changes&.any? { it.vehicle_id == v.id }, position: v.plan_goal&.position }
    end

    def place_json(p) = { source: p.source, label: p.label, address: p.address, lat: p.lat, lng: p.lng, pinned: p.pinned? }

    def legs_json(e)
      { out: e[:out].merge(leave_hm: hm(e[:out][:leave])), back: e[:back].merge(home_hm: hm(e[:back][:home])),
        km: e[:km].round(2), unknown: e[:unknown], straight_line_legs: e[:straight_line_legs] }
    end

    def gap_json(entry, list)
      i = list.index(entry)
      g = entry[:gap]
      { after_key: list[i - 1][:item][:key], before_key: entry[:item][:key], gap: g[:gap], km: g[:km]&.round(2), drive_minutes: g[:drive_minutes],
        spare: g[:spare], straight_line: g[:straight_line], verdict: g[:verdict] }
    end

    # ---- money a month (the shown date's month)

    def money(vehicle, real, day, ends)
      revenue = real.sum(0.to_d) { it.month[:revenue] }
      goal = vehicle.plan_goal
      target = Rules.target(@config, goal, vehicle.seats)
      stretch = Rules.stretch(@config, goal, vehicle.seats)
      km = km(real, day, ends)
      parts = if real.empty? then {}
      elsif vehicle.own? then own_costs(vehicle, km)
      else operator_costs(real)
      end
      shared = shared_json(vehicle, real)
      break_even = vehicle.own? ? %i[fixed driver energy maintenance].sum(0.to_d) { parts.dig(it, it == :fixed ? :total : :amount).to_d } + shared.to_h[:amount].to_d : 0.to_d
      running = %i[driver energy maintenance].sum(0.to_d) { parts.dig(it, :amount).to_d }
      gross = if real.empty? then nil
      elsif vehicle.own? then revenue - break_even
      else parts[:operator_pay] && revenue - parts[:operator_pay]
      end
      { km:, money: { revenue:, target:, stretch:, driver: nil, energy: nil, maintenance: nil, fixed: nil, operator_pay: nil, operator_pay_unset: 0,
                      **parts, shared:, running: running.round(2), break_even: break_even.round(2), gross_profit: gross&.round(2),
                      breakdown: breakdown(vehicle, real, parts, shared, km),
                      goals: Rules.goals(revenue, break_even, target, stretch) } }
    end

    # An own bus's share of the shared costs: { lines: [{ id, name, total, split_over, amount }], amount }. An idle bus is outside the
    # divisor and takes none; an operator bus has no figure (nil).
    def shared_json(vehicle, real)
      return unless vehicle.own?

      lines = real.empty? ? [] : Rules.shared_lines(@config, @shared_over)
      { lines:, amount: lines.sum(0.to_d) { it[:amount] } }
    end

    # The break-even in three groups (the (?) dialog): direct = fixed lines + driver pay and CPF, shared, variable = energy +
    # maintenance. Each group's total; they add up to `break_even`. Fixed, energy and maintenance lines carry `source` / `reason` /
    # `band` / `note` (FleetPlan::CostLines) and `records_summary` counts those from records. Nil for an idle or operator bus.
    def breakdown(vehicle, real, parts, shared, km)
      return unless vehicle.own? && real.any?

      direct = CostLines.fixed(parts[:fixed], vehicle.plate)
      direct << { key: "driver", label: "Driver pay and CPF", amount: parts[:driver][:amount], source: "pay_scheme", name: parts[:driver][:name] } if parts[:driver]
      variable = [ parts[:energy], parts[:maintenance] ]
      groups = { direct:, shared: shared[:lines].map { { key: "shared:#{it[:id]}", label: it[:name], amount: it[:amount], total: it[:total], split_over: it[:split_over] } }, variable: }
      groups.transform_values { |lines| { lines:, total: lines.sum(0.to_d) { it[:amount].to_d }.round(2) } }
            .merge(km: km[:plan_month], records_summary: CostLines.records_summary(direct + variable))
    end

    # Plan km a month: each trip's km x its runs that month, plus (empty km between trips + the legs to and from parking) on
    # every working day (the most run days of the bus's items).
    def km(real, day, ends)
      trips = real.sum { (@trip_km[it.key]&.dig(:km) || 0) * it.month[:runs] }
      days = real.map { it.month[:run_days] }.max || 0
      legs = ends ? ends[:km] : 0
      { trips_month: trips.round(1), empty_day: day[:empty_km].round(1), legs_day: legs.round(1), working_days: days,
        plan_month: (trips + ((day[:empty_km] + legs) * days)).round(1),
        straight_line_legs: day[:straight_line_legs] + (ends ? ends[:straight_line_legs] : 0) + real.sum { @trip_km[it.key]&.dig(:straight_line_legs) || 0 },
        unknown_legs: day[:unknown] + (ends ? ends[:unknown] : 0) }
    end

    # energy / maintenance: plan km x the bus's own rate from records, else the standard (CostLines adds where it came from).
    def own_costs(vehicle, km)
      energy = fuel[vehicle.id]
      driver = @drivers[vehicle.id]
      fixed = Rules.fixed_standard(@config, vehicle.plan_goal, vehicle.seats, records: records[vehicle.id] || {}, rental: vehicle.rented?)
      { driver: driver && driver_cost(driver),
        energy: CostLines.energy(energy, km[:plan_month]),
        maintenance: CostLines.maintenance(maintenance[vehicle.id], km[:plan_month], energy[:energy_type]),
        fixed: }
    end

    # Operator pay a month from each item's agreed pay (per run / day / month) or per-run budget; nil when none is set.
    def operator_costs(real)
      set = real.filter_map { it.month[:operator_pay] }
      { operator_pay: set.any? ? set.sum(0.to_d).round(2) : nil, operator_pay_unset: real.count { it.month[:operator_pay].nil? } }
    end

    def driver_cost(driver)
      @driver_costs ||= {}
      c = @driver_costs[driver.id] ||= Finance::VehiclePl.driver_month(driver, @month)
      { amount: (c[:pay] + c[:cpf][:amount]).round(2), pay: c[:pay].round(2), cpf: c[:cpf][:amount].to_d.round(2), cpf_rate: c[:cpf][:rate], name: driver.name }
    end

    def fuel = @fuel ||= FuelPerKm.many(@own_buses, config: @config, today: @today)

    def maintenance
      @maintenance ||= MaintenancePerKm.many(@own_buses, config: @config, today: @today, energy_types: fuel.transform_values { it[:energy_type] })
    end

    # Records are read only when a fixed line that can come from records has Use Records on; a rented bus always needs its rental price.
    def records
      @records ||= if @config.fixed.any? { |line, row| row[:use_records] && LINES.dig(line, :records) }
        FixedFromRecords.many(@own_buses, today: @today)
      else
        rented = @own_buses.select { (r = it.rental) && it.rented? && r.starts_on <= @today && (r.ends_on.nil? || r.ends_on >= @today) }
        rented.to_h { [ it.id, { "instalment" => it.rental.monthly_price } ] }
      end
    end

    # ---- cards

    def card(item)
      return unconfirmed_card(item) if item.unconfirmed?

      v = item.vehicle_id && @vehicles[item.vehicle_id]
      need = seats_needed(item)
      trip = item.trip
      names = item.stop_names
      today_bus = item.today_only && item.today_vehicle_id && @vehicles[item.today_vehicle_id]
      pins = item.points.compact # the first pick-up / last drop-off on the map (drag hints: straight line between cards)
      {
        key: item.key, source: item.source, one_off: item.one_off, kind: trip ? trip.kind : "school_bus", kind_name: trip ? trip.kind_name : "School Bus",
        trip_id: trip&.id, trip_run_id: item.run&.id, run_key: item.run&.key, slot_no: item.slot_no, school_route_id: item.route&.id,
        title: trip ? trip.title : item.route.title, trip_label: item.row.trip_label, start: item.start, end: item.finish,
        start_hm: hm(item.start), end_hm: hm(item.finish), vehicle_id: item.vehicle_id,
        today_only: !!item.today_only, today_vehicle: item.today_only ? today_bus && { id: today_bus.id, plate: today_bus.plate } : nil,
        revenue_month: item.month&.dig(:revenue), runs_month: item.month&.dig(:runs), run_days_month: item.month&.dig(:run_days),
        operator_pay_month: item.month&.dig(:operator_pay), price: item.one_off ? item.row.price : nil,
        pax: item.row.pax, seats_needed: need, seats_over: !!(v&.seats && need.to_i > v.seats),
        route_label: trip&.route_label, route_color: trip&.corporate_shuttle? ? trip.route_color : nil, route_text_color: trip&.corporate_shuttle? ? trip.route_text_color : nil,
        client: client_name(item), main_contractor: trip&.subcontracted? ? trip.client&.name : nil, from: names.first, to: names.last,
        from_point: pins.first&.then { |lat, lng| { lat:, lng: } }, to_point: pins.last&.then { |lat, lng| { lat:, lng: } },
        attendant: attendant(item.route), remarks: trip&.notes.to_s.lines.first&.strip.presence,
        trip_km: @trip_km[item.key]&.dig(:km)&.round(1), trip_km_straight_line_legs: @trip_km[item.key]&.dig(:straight_line_legs),
        clash: @clash_keys.include?(item.key), moved: !!item.moved,
        live_vehicle: item.moved ? item.live_vehicle_id && @vehicles[item.live_vehicle_id]&.then { { id: it.id, plate: it.plate } } : nil,
        waiting: (w = @waiting[item.key]) && !item.one_off ? { request_id: w.id, kind: w.kind, to_vehicle_id: w.to_vehicle_id, draft_id: w.fleet_plan_draft_id } : nil
      }
    end

    # The same fields as a trip's card (nil where an unconfirmed trip has nothing): text from / to, no pins, never moved or waiting.
    def unconfirmed_card(item)
      p = item.unconfirmed
      v = item.vehicle_id && @vehicles[item.vehicle_id]
      {
        key: item.key, source: item.source, one_off: false, kind: "unconfirmed", kind_name: "Unconfirmed", trip_kind: p.kind, trip_kind_name: p.kind_name,
        unconfirmed_trip_id: p.id, trip_id: nil, trip_run_id: nil, run_key: nil, slot_no: nil, school_route_id: nil,
        title: p.display_title, trip_label: nil, start: item.start, end: item.finish, start_hm: hm(item.start), end_hm: hm(item.finish),
        vehicle_id: item.vehicle_id, today_only: false, today_vehicle: nil,
        revenue_month: item.month[:revenue], runs_month: item.month[:runs], run_days_month: item.month[:run_days], operator_pay_month: nil, price: nil,
        pax: p.seats, seats_needed: p.seats, seats_over: !!(v&.seats && p.seats > v.seats),
        route_label: nil, route_color: nil, route_text_color: nil, client: p.client_name, main_contractor: nil, from: p.from_text, to: p.to_text,
        from_point: nil, to_point: nil, attendant: nil, remarks: p.note&.lines&.first&.strip.presence,
        trip_km: nil, trip_km_straight_line_legs: nil, clash: @clash_keys.include?(item.key), moved: false, live_vehicle: nil, waiting: nil,
        days: p.days, lock_version: p.lock_version
      }
    end

    def seats_needed(item) = item.route ? item.route.riders_count : item.row.pax

    def client_name(item)
      return item.unconfirmed.client_name if item.unconfirmed?
      return item.route.school.name if item.route

      t = item.trip
      (t.subcontracted? && t.service_for.presence) || t.client_end_customer&.name || t.client&.name
    end

    # School Bus routes only (trips have no attendant field): { name } when the route needs one (name nil = not picked yet).
    def attendant(route)
      return unless route
      return { name: route.attendant&.name } if route.attendant || route.attendant_required

      nil
    end

    # ---- totals

    def totals(cols, cards)
      buses = cols.reject { it[:unassigned] || it[:idle] }
      fixed = cards.reject { it[:one_off] || it[:source] == "unconfirmed" }
      unconfirmed = cards.select { it[:source] == "unconfirmed" }
      sum = ->(k) { buses.sum(0.to_d) { it[:money][k].to_d }.round(2) }
      { buses: buses.size, trips: fixed.size, unassigned: fixed.count { it[:vehicle_id].nil? }, one_off: cards.count { it[:one_off] },
        unconfirmed: unconfirmed.size, unconfirmed_revenue: unconfirmed.sum(0.to_d) { it[:revenue_month].to_d }.round(2),
        revenue: sum.(:revenue), target: sum.(:target), running: sum.(:running),
        fixed: buses.sum(0.to_d) { it[:money][:fixed]&.dig(:total).to_d }.round(2), shared: buses.sum(0.to_d) { it[:money][:shared]&.dig(:amount).to_d }.round(2), operator_pay: sum.(:operator_pay),
        break_even: sum.(:break_even), gross_profit: buses.sum(0.to_d) { it[:money][:gross_profit].to_d }.round(2),
        clashes: buses.sum { it[:clashes].size }, tight_gaps: buses.sum { |c| c[:gaps].count { %w[tight cant].include?(it[:verdict]) } },
        straight_line_legs: buses.sum { it[:km][:straight_line_legs] }, unknown_legs: buses.sum { it[:km][:unknown_legs] } }
    end

    def hm(min) = min && format("%02d:%02d", (min / 60) % 24, min % 60)
  end
end
