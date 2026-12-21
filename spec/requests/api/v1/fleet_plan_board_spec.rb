require "rails_helper"

# V4-F2: Plan's Live board for a day and Best Bus for This Trip. Today is Tuesday 15/12/2026; the board shows Monday 21/12.
# No OSRM in tests: every leg is the straight line at 30 km/h (2 minutes a km), flagged straight_line.
RSpec.describe "Plan board" do
  let(:company) { create(:company) }
  let(:member) { create(:user, company:) }
  let(:date) { "2026-12-21" }
  let(:a) { [ 1.30, 103.80 ] }
  let(:b) { [ 1.30, 103.85 ] }
  let(:park) { [ 1.32, 103.80 ] }
  let(:weekdays_in_december) { (Date.new(2026, 12, 1)..Date.new(2026, 12, 31)).count(&:on_weekday?) }
  let!(:f) do
    within_tenant(company) do
      shah = create(:operator, name: "Shah Fauzi")
      other = create(:operator, name: "Lim Coaches")
      pd1 = create(:vehicle, plate: "PD1001A", seats: 13)
      pd2 = create(:vehicle, plate: "PD2002B", seats: 45)
      pc3 = create(:vehicle, plate: "PC3003C", seats: 45, operator: shah)
      pc4 = create(:vehicle, plate: "PC4004D", seats: 40, operator: other)
      eric = create(:driver, name: "Eric Pang")
      VehicleDriverSchedule.create!(vehicle: pd1, driver: eric, starts_on: Date.new(2026, 10, 1))
      DriverParking.create!(driver: eric, address: "Bedok car park", lat: park[0], lng: park[1], starts_on: Date.new(2026, 10, 1))
      trip = lambda do |title, from, to, bus, start, finish, **attrs|
        create(:trip, :weekdays, title:, start_time: start, end_time: finish, price: 100, price_basis: "trip",
                                 stops_attributes: [ { position: 0, name: "#{title} start", use: "pu", lat: from[0], lng: from[1] },
                                                     { position: 1, name: "#{title} end", use: "do", lat: to[0], lng: to[1] } ],
                                 vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: bus&.id } ], **attrs)
      end
      t1 = trip.("Morning Run", a, b, pd1, "07:00", "08:00", notes: "Gate 3 only\nsecond line")
      t2 = trip.("Office Run", b, a, pd1, "08:10", "09:00")
      t3 = trip.("Monthly Contract", a, b, pd1, "09:30", "10:00", price: 1400, price_basis: "month", pax: 20)
      t4 = trip.("Operator Run", a, b, nil, "07:00", "08:00", price: 200)
      Assignments::Create.call(trip: t4, effective_from: Date.new(2026, 12, 1), slots: [ [ nil, 1 ] ], assignee: "operator", vehicle: pc3, user: nil,
                               pay_amount: 3000, pay_basis: "month")
      school = School.create!(name: "St. Stephen's School")
      school.bus_size_rates.create!(bus_type: "MEDIUM_23", monthly: 4200)
      plan = school.plans.create!(name: "AM Plan", session: "am", effective_from: Date.new(2026, 10, 1), in_use: true)
      route = plan.routes.create!(number: 1, label: "AM 1", start_time: "06:30", end_time: "07:20", bus_type: "MEDIUM_23", riders_count: 30)
      route.stops.create!(position: 0, name: "Bedok Mall", lat: 1.325, lng: 103.93)
      route.stops.create!(position: 1, name: "St. Stephen's School", lat: 1.327, lng: 103.92)
      route.vehicle_changes.create!(vehicle: pc4, effective_from: Date.new(2026, 10, 1))
      { pd1:, pd2:, pc3:, pc4:, t1:, t2:, t3:, t4:, route: }
    end
  end

  before do
    travel_to Time.zone.local(2026, 12, 15, 9, 0)
    sign_in_as(member)
  end

  def key(trip) = "trip:#{trip.id}:run:0:slot:1"
  def column(vehicle) = json.dig(:data, :columns).find { it[:id] == vehicle&.id }
  def card(k) = json.dig(:data, :cards).find { it[:key] == k }
  def drive(from, to) = ((Roads.straight_km(from, to) / 30 * 60) + 5).round

  it "shows Unassigned, every own bus, operator buses with fixed trips; the cards with their month; gaps, legs and money per bus" do
    get api_v1_fleet_plan_board_path, params: { date: }
    expect(response).to have_http_status(:ok), json.inspect
    data = json[:data]
    expect(data.dig(:columns).map { it[:id] }).to eq([ nil, f[:pd1].id, f[:pd2].id, f[:pc3].id ])
    expect(data).to include(date:, month: "2026-12-01", beyond_horizon: false, hidden_sb_operator_count: 1)
    expect(data[:cards].map { it[:key] }).to contain_exactly(key(f[:t1]), key(f[:t2]), key(f[:t3]), key(f[:t4]))

    expect(card(key(f[:t1]))).to include(kind: "ad_hoc", title: "Morning Run", start_hm: "07:00", end_hm: "08:00", vehicle_id: f[:pd1].id,
                                         revenue_month: (100 * weekdays_in_december).to_d.to_s, runs_month: weekdays_in_december,
                                         from: "Morning Run start", to: "Morning Run end", remarks: "Gate 3 only", today_only: false, clash: false, moved: false)
    expect(card(key(f[:t1]))).to include(from_point: { lat: a[0], lng: a[1] }, to_point: { lat: b[0], lng: b[1] })
    # per month price: the agreed figure once, not the rounded run shares
    expect(card(key(f[:t3]))).to include(revenue_month: "1400.0", seats_needed: 20, seats_over: true)

    pd1 = column(f[:pd1])
    expect(pd1).to include(plate: "PD1001A", ownership: "own", driver: include(name: "Eric Pang"), idle: false,
                           card_keys: [ key(f[:t1]), key(f[:t2]), key(f[:t3]) ].sort_by { data[:cards].map { it[:key] }.index(it) })
    expect(pd1[:home]).to include(source: "driver", label: "Eric Pang's parking", pinned: true)
    expect(pd1.dig(:legs, :out)).to include(leave: 420 - drive(park, a), straight_line: true)
    expect(pd1.dig(:legs, :back)).to include(home: 600 + drive(b, park))
    # 08:00 at B → 08:10 from B: 0 km, the 5 minutes to get going = 5 to spare (tight); 09:00 at A → 09:30 from A: good
    expect(pd1[:gaps].map { it.slice(:after_key, :before_key, :spare, :verdict) })
      .to eq([ { after_key: key(f[:t1]), before_key: key(f[:t2]), spare: 5, verdict: "tight" },
               { after_key: key(f[:t2]), before_key: key(f[:t3]), spare: 25, verdict: "good" } ])

    money = pd1[:money]
    revenue = (200 * weekdays_in_december) + 1400
    expect(money).to include(revenue: revenue.to_d.to_s, target: "7500.0", stretch: "9000.0", operator_pay: nil)
    expect(money[:fixed]).to include(total: "3416.67", own: false)
    expect(money[:energy]).to include(source: "standard", reason: "not_enough_records", band: "s", energy_type: "diesel", rate: "0.35")
    expect(money[:maintenance]).to include(rate: "0.08")
    expect(money[:driver]).to include(name: "Eric Pang", amount: "0.0")
    km = pd1[:km]
    expect(km[:working_days]).to eq(weekdays_in_december)
    expect(km[:plan_month]).to be_within(0.05 * km[:working_days]).of(km[:trips_month] + ((km[:empty_day] + km[:legs_day]) * km[:working_days]))
    expect(km[:straight_line_legs]).to be_positive
    break_even = money[:fixed][:total].to_d + money[:energy][:amount].to_d + money[:maintenance][:amount].to_d
    expect(money[:break_even].to_d).to eq(break_even)
    expect(money[:gross_profit].to_d).to eq(revenue - break_even)
    expect(money[:goals]).to include(band: "be")

    pc3 = column(f[:pc3])
    expect(pc3).to include(ownership: "operator", operator: { id: f[:pc3].operator_id, name: "Shah Fauzi" }, driver: nil, home: nil, legs: nil)
    expect(pc3[:money]).to include(operator_pay: "3000.0", operator_pay_unset: 0, break_even: "0.0", fixed: nil,
                                   gross_profit: ((200 * weekdays_in_december) - 3000).to_d.to_s)
    expect(column(f[:pd2])).to include(idle: true, card_keys: [])
    expect(column(f[:pd2])[:money]).to include(revenue: "0.0", gross_profit: nil, driver: nil, fixed: nil)

    expect(data[:totals]).to include(buses: 2, trips: 4, unassigned: 0, one_off: 0, operator_pay: "3000.0", clashes: 0, tight_gaps: 1)
  end

  it "brings back operator buses that only run School Bus routes; a route is costed at its operator pay" do
    get api_v1_fleet_plan_board_path, params: { date:, show_sb_operator: 1 }
    expect(json.dig(:data, :columns).map { it[:id] }.last).to eq(f[:pc4].id)
    route = card("route:#{f[:route].id}")
    expect(route).to include(kind: "school_bus", kind_name: "School Bus", title: "#{f[:route].school.short} AM 1", client: "St. Stephen's School",
                             from: "Bedok Mall", to: "St. Stephen's School", seats_needed: 30, vehicle_id: f[:pc4].id)
    expect(route[:revenue_month].to_d).to be_positive
    expect(column(f[:pc4]).dig(:money, :operator_pay)).to eq(route[:revenue_month])
  end

  it "marks a one-day move as Today only, adds one-off trips when asked, and works past the 120-day horizon" do
    within_tenant(company) do
      Occurrences::Sync.call(trips: [ f[:t1] ])
      TripOccurrence.where(trip_id: f[:t1].id, date: Date.new(2026, 12, 21)).update_all(vehicle_id: f[:pd2].id)
      create(:trip, title: "Charter", starts_on: Date.new(2026, 12, 21), start_time: "12:00", end_time: "13:00",
                    vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: f[:pd2].id } ])
    end
    get api_v1_fleet_plan_board_path, params: { date:, one_off: "1" }
    expect(card(key(f[:t1]))).to include(vehicle_id: f[:pd1].id, today_only: true, today_vehicle: { id: f[:pd2].id, plate: "PD2002B" })
    one = json.dig(:data, :cards).find { it[:one_off] }
    expect(one).to include(title: "Charter", vehicle_id: f[:pd2].id, revenue_month: nil)
    expect(column(f[:pd2])).to include(idle: true)
    expect(json.dig(:data, :totals)).to include(one_off: 1, trips: 4)

    get api_v1_fleet_plan_board_path, params: { date: "2027-06-07" } # a Monday past the horizon: no stored runs, same pattern
    expect(json[:data]).to include(beyond_horizon: true)
    expect(json.dig(:data, :cards).size).to eq(4)
    expect(card(key(f[:t1]))).to include(vehicle_id: f[:pd1].id, today_only: false)
  end

  it "splits the shared fixed costs over the own buses running a fixed trip; adds them to break-even, gross profit and goals; groups the breakdown" do
    within_tenant(company) do
      create(:trip, :weekdays, title: "Second Bus Run", start_time: "07:00", end_time: "08:00", price: 100, price_basis: "trip",
                               vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: f[:pd2].id } ])
      pd5 = create(:vehicle, plate: "PD5005E", seats: 13)
      create(:trip, title: "Charter", starts_on: Date.new(2026, 12, 21), start_time: "12:00", end_time: "13:00",
                    vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: pd5.id } ])
    end
    patch api_v1_fleet_plan_settings_path, params: { shared: [ { name: "Office rent", amount: 6000 }, { name: "", amount: 1000 }, { name: "", amount: "" }, { name: "Draft", amount: 0 } ] }, as: :json
    expect(response).to have_http_status(:ok), json.inspect
    expect(json.dig(:data, :shared).map { it.slice(:name, :amount) }).to eq([ { name: "Office rent", amount: "6000.0" }, { name: "Shared cost", amount: "1000.0" }, { name: "Draft", amount: "0.0" } ])
    expect(json.dig(:data, :shared_total)).to eq("7000.0")

    get api_v1_fleet_plan_board_path, params: { date:, one_off: "1" }
    pd1 = column(f[:pd1])
    shared = pd1.dig(:money, :shared)
    expect(shared[:lines].map { it.slice(:name, :total, :split_over, :amount) })
      .to eq([ { name: "Office rent", total: "6000.0", split_over: 2, amount: "3000.0" }, { name: "Shared cost", total: "1000.0", split_over: 2, amount: "500.0" } ])
    expect(shared[:amount]).to eq("3500.0")
    money = pd1[:money]
    parts = money[:fixed][:total].to_d + money[:energy][:amount].to_d + money[:maintenance][:amount].to_d + money[:driver][:amount].to_d
    expect(money[:break_even].to_d).to eq(parts + 3500)
    expect(money[:gross_profit].to_d).to eq(money[:revenue].to_d - money[:break_even].to_d)

    breakdown = money[:breakdown]
    expect(breakdown[:direct][:lines].map { it[:key] }).to eq(%w[instalment insurance road_tax driver])
    expect(breakdown[:shared][:lines].map { it[:label] }).to eq([ "Office rent", "Shared cost" ])
    expect(breakdown[:variable][:lines].map { it[:key] }).to eq(%w[energy maintenance])
    expect(breakdown[:variable][:lines].first).to include(label: "Fuel", km: money[:energy][:km], source: "standard", reason: "not_enough_records")
    expect(breakdown[:direct][:lines].first).to include(key: "instalment", source: "standard", reason: "not_enough_records", band: "s",
                                                        note: "Standard for up to 15 seats · not enough records yet")
    expect(breakdown[:direct][:lines].last).to include(key: "driver", source: "pay_scheme")
    expect(breakdown[:records_summary]).to eq(from_records: 0, lines: 5) # 3 fixed lines + fuel + maintenance; driver pay has no tag
    expect(breakdown.slice(:direct, :shared, :variable).sum { it.last[:total].to_d }).to eq(money[:break_even].to_d)
    expect(breakdown[:shared][:total]).to eq("3500.0")

    expect(column(f[:pd2]).dig(:money, :shared, :amount)).to eq("3500.0")
    one_off_only = json.dig(:data, :columns).find { it[:plate] == "PD5005E" }
    expect(one_off_only).to include(idle: true)
    expect(one_off_only[:money]).to include(shared: { lines: [], amount: "0.0" }, breakdown: nil, break_even: "0.0")
    expect(column(f[:pc3])[:money]).to include(shared: nil, breakdown: nil, break_even: "0.0")
    expect(json.dig(:data, :totals, :shared)).to eq("7000.0")
  end

  it "ranks every bus for one card (Best Bus for This Trip)" do
    get api_v1_fleet_plan_board_fit_path, params: { date:, key: key(f[:t2]) }
    expect(response).to have_http_status(:ok), json.inspect
    buses = json.dig(:data, :buses)
    expect(buses.map { [ it[:plate], it[:verdict], it[:label], it[:current], it[:best] ] })
      .to eq([ [ "PD2002B", "good", "Good fit", false, true ], [ "PD1001A", "tight", "Tight", true, false ], [ "PC3003C", "tight", "Tight", false, false ] ])
    pd1 = buses.find { it[:plate] == "PD1001A" }
    expect(pd1[:before]).to include(key: key(f[:t1]), title: "Morning Run", spare: 5, verdict: "tight")
    expect(pd1[:after]).to include(key: key(f[:t3]), spare: 25)
    expect(buses.first).to include(spare: nil, extra_km: nil, before: nil, after: nil)

    get api_v1_fleet_plan_board_fit_path, params: { date:, key: "trip:0:run:0:slot:1" }
    expect(response).to have_http_status(:not_found)
  end

  it "refuses a date it cannot read; a Convoy Admin can look" do
    get api_v1_fleet_plan_board_path, params: { date: "2026-13-01" }
    expect(response).to have_http_status(:unprocessable_content)
    get api_v1_fleet_plan_board_path, params: { date: "2030-01-01" }
    expect(json.dig(:error, :message)).to eq("Pick a date from a year back to two years ahead")

    sign_in_as(create(:user, :convoy_admin))
    patch api_v1_session_path, params: { company_id: company.id }, as: :json
    get api_v1_fleet_plan_board_path, params: { date: }
    expect(response).to have_http_status(:ok)
  end

  it "reads the same number of queries with more trips and buses (no query per card or bus)" do
    count = lambda do
      n = 0
      sub = ActiveSupport::Notifications.subscribe("sql.active_record") { |e| n += 1 unless e.payload[:name].in?([ "SCHEMA", "CACHE" ]) }
      get api_v1_fleet_plan_board_path, params: { date: }
      n
    ensure
      ActiveSupport::Notifications.unsubscribe(sub)
    end
    before = count.()
    within_tenant(company) do
      3.times do |i|
        bus = create(:vehicle, plate: "PD90#{i}X", seats: 13)
        create(:trip, :weekdays, title: "Extra #{i}", start_time: "11:00", end_time: "12:00", vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: bus.id } ])
      end
    end
    expect(count.()).to be <= before + 2
  end

  it "takes a bus's own records first for energy and maintenance (V6-E1); Use Records off takes the standard; the 36+ band for a big bus" do
    within_tenant(company) do
      [ [ 60, 10_000, 90 ], [ 30, 10_400, 140 ], [ 2, 10_900, 160 ] ].each do |ago, odometer, cost|
        FuelEntry.create!(vehicle: f[:pd1], date: Date.new(2026, 12, 15) - ago, kind: "diesel", quantity: 40, cost:, odometer:)
      end
      MaintenanceVisit.create!(vehicle: f[:pd1], workshop: Workshop.create!(name: "Ah Huat Motor Works"), date: Date.new(2026, 11, 1), start_time: 540, end_time: 600,
                               status: "completed", odometer: 9_800, lines_attributes: [ { position: 0, line_type: "part", description: "Service", quantity: 1, unit_price: 100 } ])
    end
    get api_v1_fleet_plan_board_path, params: { date: }
    breakdown = column(f[:pd1]).dig(:money, :breakdown)
    energy, maintenance = breakdown[:variable][:lines]
    expect(energy).to include(source: "records", reason: nil, km_window: 900, rate: (300.to_d / 900).round(4).to_s)
    expect(energy[:note]).to end_with("· from this bus's fuel log, 900 km in 90 days")
    expect(maintenance).to include(source: "records", km_window: 1100, visits: 1, rate: (109.to_d / 1100).round(4).to_s) # odometers 9,800 (visit) … 10,900 (fuel)
    expect(breakdown[:records_summary]).to eq(from_records: 2, lines: 5)

    patch api_v1_fleet_plan_settings_path, params: { use_records_energy: false, use_records_maintenance: false }, as: :json
    get api_v1_fleet_plan_board_path, params: { date: }
    pd1 = column(f[:pd1])
    expect(pd1.dig(:money, :energy)).to include(source: "standard", reason: "records_off", rate: "0.35")
    expect(pd1.dig(:money, :breakdown, :variable, :lines, 1)).to include(source: "standard", reason: "records_off",
                                                                        note: end_with("· diesel standard for up to 15 seats · Use records is off"))
    expect(column(f[:pd2])).to include(size: "b")
  end

  it "carries the fields the filters need: size, ownership_type, team and below_break_even (V6-E2)" do
    team = within_tenant(company) { create(:vehicle_team, name: "Airport", color: "#112233") }
    within_tenant(company) { f[:pd1].update!(vehicle_team: team) }
    # a cheap fixed item on an own bus: its month's revenue is under the break-even (fixed costs stand even with the default settings)
    within_tenant(company) do
      cheap = create(:vehicle, plate: "PD9009Z", seats: 20)
      trip = create(:trip, :weekdays, title: "Cheap Run", start_time: "11:00", end_time: "11:30", price: 1, price_basis: "trip",
                                      stops_attributes: [ { position: 0, name: "A", use: "pu", lat: a[0], lng: a[1] }, { position: 1, name: "B", use: "do", lat: b[0], lng: b[1] } ],
                                      vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: cheap.id } ])
      Occurrences::Sync.call(trips: [ trip ], routes: [], from: Date.new(2026, 12, 15))
      f[:cheap] = cheap
    end

    get api_v1_fleet_plan_board_path, params: { date: }
    expect(response).to have_http_status(:ok), json.inspect
    expect(column(f[:pd1])).to include(size: "s", size_label: "Up to 15 seats", ownership: "own", ownership_type: "own",
                                       team: { id: team.id, name: "Airport", color: "#112233" })
    expect(column(f[:pd2])).to include(size: "b", size_label: "36–55 seats", ownership_type: "own", team: nil, below_break_even: false) # idle
    expect(column(f[:pc3])).to include(ownership: "operator", ownership_type: "managed", below_break_even: false)
    expect(column(f[:cheap])).to include(size: "m", size_label: "16–35 seats", below_break_even: true)
    expect(column(f[:cheap]).dig(:money, :goals, :band)).to eq("below")
    expect(column(nil)).not_to have_key(:below_break_even)
  end

  it "reads external for an external operator's bus" do
    external = within_tenant(company) { create(:operator, :external, name: "Far Coaches") }
    within_tenant(company) { f[:pc3].update!(operator: external) }
    get api_v1_fleet_plan_board_path, params: { date: }
    expect(column(f[:pc3])).to include(ownership: "operator", ownership_type: "external")
  end
end
