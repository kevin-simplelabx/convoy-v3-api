require "rails_helper"

# Convoy Driver app › My Earnings (V2 24/11/2026, B4–B6): HR > Earnings > Show Pay to Drivers (live | confirmed | off,
# audited), the month card (parts, runs by day, on hold), the statement of earlier months, months back to the first pay
# month (R10), and operator drivers / drivers with nothing yet.
RSpec.describe "Driver app earnings" do
  let(:company) { create(:company, name: "SimpleDrive") }
  let!(:f) do
    within_tenant(company) do
      van = create(:vehicle_type, name: "Van", seats: 13)
      plan = PayRatePlan.create!(name: "Flat")
      period = plan.periods.create!(name: "All Day", days: PayRatePeriod::DAYS)
      period.ranges.create!(start_time: "00:00", end_time: "23:59")
      period.rates.create!(vehicle_type: van, per_trip: 14, per_hour: 10)
      PayScheme.create!(name: "Basic", rate_plan: plan, basic_salary: 500, is_default: true)
      eric = create(:driver, name: "Eric Pang", phone: "+6591234567")
      bus = create(:vehicle, plate: "PD1234A", seats: 13)
      bus.driver_schedules.create!(driver: eric, starts_on: Date.new(2026, 9, 1))
      trip = create(:trip, title: "Office Shuttle")
      occ = ->(date, from, to, **attrs) do
        TripOccurrence.create!({ trip:, date:, start_time: from, end_time: to, starts_at: date.in_time_zone.change(hour: from / 60),
                                 ends_at: date.in_time_zone.change(hour: to / 60), started_at: date < Date.new(2026, 11, 20) ? date.in_time_zone.change(hour: from / 60) : nil,
                                 ended_at: date < Date.new(2026, 11, 20) ? date.in_time_zone.change(hour: to / 60) : nil, kind: "ad_hoc", trip_label: "TID-#{date.day}-#{from}",
                                 vehicle: bus, driver: eric, trip_value: 1, run_key: "r#{date}#{from}", slot_no: from }.merge(attrs))
      end
      runs = [ occ.(Date.new(2026, 10, 6), 480, 540), occ.(Date.new(2026, 10, 7), 480, 540, trip_value: 1.5),
               occ.(Date.new(2026, 11, 3), 480, 540), occ.(Date.new(2026, 11, 4), 480, 540, issue_raised_at: Time.zone.local(2026, 11, 5), issue_reason: "Late"),
               occ.(Date.new(2026, 11, 5), 480, 540, status: "cancelled", cancelled_at: Time.zone.local(2026, 11, 4)),
               occ.(Date.new(2026, 11, 25), 480, 540) ]
      { eric:, runs: }
    end
  end
  let(:eric) { f[:eric] }
  let(:admin) { create(:user, :admin, company:, name: "Marcus Lim") }

  before { travel_to Time.zone.local(2026, 11, 20, 9, 0) }

  def earnings(token, **params)
    get api_v1_driver_app_earnings_path, params:, headers: as(token)
    json
  end

  def config(token) = (get(api_v1_driver_app_config_path, headers: as(token)) && json.dig(:data, :earnings))

  it "shows this month in progress, earlier months with their statement, and back to the first pay month" do
    token = driver_token("91234567")
    expect(config(token)).to eq(visible: true, scope: "live", own: true)

    data = earnings(token)[:data]
    expect(data).to include(state: "ok", scope: "live", month: "2026-11", current: true, status: "in_progress", total: "514.0",
                            held: 1, deductions: "0.0", statement: nil, company_name: "SimpleDrive")
    expect(data[:months]).to eq([ { month: "2026-11", confirmed: false }, { month: "2026-10", confirmed: false } ])
    expect(data[:parts]).to eq([ { key: "basic", label: "Basic salary", amount: "500.0" },
                                 { key: "trip_pay", label: "Trip pay", amount: "14.0", trips: 1, trip_value: "1.0", rate: "14.0" } ])
    # The 25th is upcoming: not listed. The held run has no reason (office note).
    expect(data[:days].map { |d| [ d[:date], d[:total], d[:runs].map { |r| [ r[:status], r[:amount] ] } ] })
      .to eq([ [ "2026-11-05", "0.0", [ [ "cancelled", nil ] ] ], [ "2026-11-04", "0.0", [ [ "on_hold", nil ] ] ], [ "2026-11-03", "14.0", [ [ "completed", "14.0" ] ] ] ])
    expect(data[:days].flat_map { |d| d[:runs] }.first.keys).not_to include(:issue)

    october = earnings(token, month: "2026-10")[:data]
    expect(october).to include(status: "to_confirm", current: false, total: "535.0", confirmed: nil)
    expect(october[:statement]).to include(company: "SimpleDrive", driver: "Eric Pang", plate: "PD1234A", month: "2026-10", confirmed: nil, total: "535.0")
    expect(october.dig(:statement, :schemes)).to eq([ { from: "2026-10-01", to: "2026-10-31", name: "Basic", rate_plan: "Flat" } ])
    expect(october.dig(:statement, :breakdown, 0, :rows).first).to include(label: "Basic Salary", amount: "500.0", key: "base")
    expect(october.dig(:statement, :runs).map { |r| [ r[:title], r[:status], r[:amount] ] }).to eq([ [ "Office Shuttle", "completed", "14.0" ], [ "Office Shuttle", "completed", "21.0" ] ])

    sign_in_as(admin)
    post api_v1_pay_earning_confirm_path(eric), params: { month: "2026-10" }
    confirmed = earnings(token, month: "2026-10")[:data]
    expect(confirmed).to include(status: "confirmed", total: "535.0", confirmed: hash_including(by: "Marcus Lim"))
    expect(confirmed[:parts]).to eq([ { key: "basic", label: "Basic salary", amount: "500.0" },
                                      { key: "trip_pay", label: "Trip pay", amount: "35.0", trips: 2, trip_value: "2.5", rate: "14.0" } ])
    expect(confirmed.dig(:statement, :confirmed)).to include(by: "Marcus Lim")

    expect(earnings(token, month: "2026-09").dig(:error, :message)).to eq("Pick a month from October 2026 to November 2026")
    expect(earnings(token, month: "2026-12").dig(:error, :message)).to eq("Pick a month from October 2026 to November 2026")
    expect(earnings(token, month: "Nov").dig(:error, :message)).to eq("Pick a month like 2026-11")
    expect(earnings(token, month: "2026-11-01").dig(:error, :message)).to eq("Pick a month like 2026-11")
  end

  # API-ISSUES #35: a month with a School Bus run answered 500 (the run's route preloaded a school it reaches through its plan).
  it "loads a month with a School Bus run, in the app and in HR > Earnings" do
    within_tenant(company) do
      school = School.create!(name: "St. Stephen's School", short_name: "SSS")
      route = school.plans.create!(name: "Term 4 AM", session: "am", effective_from: Date.new(2026, 10, 1), in_use: true)
                    .routes.create!(number: 1, label: "AM 1", start_time: "06:30", end_time: "07:20", bus_type: "LARGE_40", seats: 40)
      date = Date.new(2026, 11, 10)
      TripOccurrence.create!(school_route: route, date:, start_time: 390, end_time: 440, starts_at: date.in_time_zone.change(hour: 6, min: 30),
                             ends_at: date.in_time_zone.change(hour: 7, min: 20), kind: "school_route", trip_label: "SSS-AM1",
                             vehicle: Vehicle.find_by!(plate: "PD1234A"), driver: eric, trip_value: 1, run_key: "sss-am1-#{date}", slot_no: 1)
    end

    data = earnings(driver_token("91234567"), month: "2026-11")[:data]
    expect(data[:days].flat_map { |d| d[:runs] }.map { it[:title] }).to include("SSS AM 1")

    sign_in_as(admin)
    get api_v1_pay_earning_path(eric), params: { month: "2026-11" }
    expect(response).to have_http_status(:ok)
  end

  it "follows Show Pay to Drivers: confirmed months only, or hidden" do
    token = driver_token("91234567")
    sign_in_as(admin)

    patch api_v1_pay_earnings_visibility_path, params: { pay_visibility: "confirmed" }, as: :json
    expect(json[:data]).to eq(pay_visibility: "confirmed")
    expect(config(token)).to eq(visible: true, scope: "confirmed", own: true)
    expect(earnings(token)[:data]).to include(state: "no_earnings", months: [], month: nil)

    post api_v1_pay_earning_confirm_path(eric), params: { month: "2026-10" }
    data = earnings(token)[:data]
    expect(data).to include(state: "ok", month: "2026-10", status: "confirmed", months: [ { month: "2026-10", confirmed: true } ])
    expect(earnings(token, month: "2026-11").dig(:error, :message)).to eq("Your company shows your pay once a month is confirmed. Pick an earlier month")

    patch api_v1_pay_earnings_visibility_path, params: { pay_visibility: "off" }, as: :json
    expect(config(token)).to eq(visible: false, scope: nil, own: true)
    expect(earnings(token)[:error]).to include(code: "earnings_hidden", message: "Your company does not show pay in the app")
    expect(response).to have_http_status(:forbidden)

    get api_v1_pay_earnings_path, params: { month: "2026-10" }
    expect(json.dig(:meta, :pay_visibility)).to eq("off")
    get api_v1_pay_audit_log_path, params: { item: "driver_app" }
    expect(json[:data].map { |e| [ e[:action], e[:item_label], e[:name], e[:details] ] })
      .to eq([ [ "update", "Driver App", "SimpleDrive", "Show Pay to Drivers: Don't Show" ],
               [ "update", "Driver App", "SimpleDrive", "Show Pay to Drivers: Confirmed Months Only" ] ])

    patch api_v1_pay_earnings_visibility_path, params: { pay_visibility: "weekly" }, as: :json
    expect(json.dig(:error, :message)).to eq("Pick one of: This Month and Confirmed Months, Confirmed Months Only or Don't Show")
  end

  it "lets only finance users change the setting" do
    sign_in_as(create(:user, company:, permissions: %w[finview]))
    patch api_v1_pay_earnings_visibility_path, params: { pay_visibility: "off" }, as: :json
    expect(response).to have_http_status(:forbidden)
    expect(company.reload.pay_visibility).to eq("live")
  end

  it "tells operator drivers their pay comes from their own company, and new drivers there is nothing yet" do
    within_tenant(company) do
      create(:operator_driver, name: "Tony Tan", phone: "+6597654321", operator: create(:operator, name: "Hup Seng"))
      create(:driver, name: "New Driver", phone: "+6598887777")
    end
    tony = driver_token("97654321")
    expect(config(tony)).to eq(visible: true, scope: "live", own: false)
    expect(earnings(tony)[:data]).to include(state: "not_own_driver", months: [], parts: nil)

    expect(earnings(driver_token("98887777"))[:data]).to include(state: "no_earnings", scope: "live", months: [])
  end
end
