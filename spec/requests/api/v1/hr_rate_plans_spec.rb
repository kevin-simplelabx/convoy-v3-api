require "rails_helper"

# HR > Rate Plans: save the whole plan, rate lookup (overnight, PH, priority), coverage, lock / unlock, permissions.
RSpec.describe "HR rate plans" do
  let(:company) { create(:company) }
  let(:finance) { create(:user, company:, name: "Marcus Lim", permissions: %w[hr]) }
  let!(:types) { within_tenant(company) { { van: create(:vehicle_type, name: "Van", seats: 13), coach: create(:vehicle_type, name: "Coach", seats: 45) } } }

  def body(**over)
    { rate_plan: { name: "Standard", vehicle_type_ids: [ types[:van].id ],
                   periods: [
                     { name: "Day", days: %w[mon tue wed thu fri], ranges: [ { start_time: "07:00", end_time: "21:00" } ],
                       rates: [ { vehicle_type_id: types[:van].id, per_trip: 14, per_hour: 10 } ] },
                     { name: "Night", days: %w[mon tue wed thu fri], ranges: [ { start_time: "21:00", end_time: "07:00" } ],
                       rates: [ { vehicle_type_id: types[:van].id, per_trip: 17, per_hour: 13 } ] },
                     { name: "Weekend and PH", days: %w[sat sun ph], takes_priority: true, ranges: [ { start_time: "00:00", end_time: "23:59" } ],
                       rates: [ { vehicle_type_id: types[:van].id, per_trip: 18 } ] }
                   ] }.merge(over) }
  end

  before { sign_in_as(finance) }

  it "keeps one Takes Priority period on the plan and refuses two" do
    post api_v1_pay_rate_plans_path, params: body, as: :json
    plan = json[:data]
    expect(plan[:periods].map { |p| p[:takes_priority] }).to eq([ false, false, true ])
    expect(plan[:priority_period_id]).to eq(plan[:periods].last[:id])

    two = body[:rate_plan][:periods].map { |p| p.merge(takes_priority: true) }
    patch api_v1_pay_rate_plan_path(plan[:id]), params: body(periods: two), as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(json[:error]).to include(code: "one_priority", message: "More than one period takes priority. Keep it on one period and turn it off on the others")

    moved = body[:rate_plan][:periods].each_with_index.map { |p, i| p.merge(takes_priority: i.zero?) }
    patch api_v1_pay_rate_plan_path(plan[:id]), params: body(periods: moved), as: :json
    expect(json[:data][:periods].map { |p| p[:takes_priority] }).to eq([ true, false, false ])

    patch api_v1_pay_rate_plan_path(plan[:id]), params: body(periods: moved.map { |p| p.except(:takes_priority) }), as: :json
    expect(json[:data]).to include(priority_period_id: nil)
  end

  it "lets the priority period win where periods overlap, else the first in order" do
    van = types[:van].id
    overlap = [ { name: "A", days: %w[mon], ranges: [ { start_time: "08:00", end_time: "12:00" } ], rates: [ { vehicle_type_id: van, per_trip: 10 } ] },
                { name: "B", days: %w[mon], ranges: [ { start_time: "08:00", end_time: "12:00" } ], rates: [ { vehicle_type_id: van, per_trip: 20 } ] } ]
    mon = Date.new(2026, 11, 2)
    rate = lambda do |periods|
      post api_v1_pay_rate_plans_path, params: body(name: "P#{periods.hash}", periods:), as: :json
      within_tenant(company) { Pay::RateLookup.new(PayRatePlan.find(json.dig(:data, :id))).rate(mon, 9 * 60, van)[:per_trip] }
    end
    expect(rate.call(overlap)).to eq(10)
    expect(rate.call([ overlap.first, overlap.last.merge(takes_priority: true) ])).to eq(20)
  end

  it "saves a plan, finds the rate of a moment and shows coverage" do
    post api_v1_pay_rate_plans_path, params: body(periods: []), as: :json
    expect(json.dig(:error, :message)).to eq("Add at least one period, such as Weekday or Night, with its days and times")

    post api_v1_pay_rate_plans_path, params: body, as: :json
    expect(response).to have_http_status(:created), json.inspect
    plan = json[:data]
    expect(plan[:periods].second).to include(name: "Night", ranges: [ { start_time: "21:00", end_time: "07:00", ends_next_day: true } ])

    lookup = within_tenant(company) do
      PublicHoliday.create!(date: Date.new(2026, 11, 9), name: "Deepavali")
      Pay::RateLookup.new(PayRatePlan.find(plan[:id]).tap { |p| p.periods.load }, holidays: Set[Date.new(2026, 11, 9)])
    end
    tue = Date.new(2026, 11, 3)
    expect(lookup.rate(tue, 8 * 60, types[:van].id)).to include(per_trip: 14)
    expect(lookup.rate(tue, (23 * 60) + 30, types[:van].id)).to include(per_trip: 17)
    expect(lookup.rate(tue, 1440 + 120, types[:van].id)).to include(per_trip: 17) # 02:00 Wed: Tue night
    expect(lookup.rate(Date.new(2026, 11, 9), 8 * 60, types[:van].id)).to include(per_trip: 18) # Monday PH
    expect(lookup.rate(Date.new(2026, 11, 8), 8 * 60, types[:coach].id)).to include(per_trip: 0) # type not in plan

    get coverage_api_v1_pay_rate_plan_path(plan[:id])
    rows = json.dig(:data, :rows)
    expect(rows[1][:cells][0]).to eq(plan[:periods][1][:id]) # Tue 00:15: Monday's night
    expect(rows[0][:cells][0]).to be_nil # Mon 00:15: Sunday has no night period
    expect(json.dig(:data, :gaps)).to eq([ { day: "mon", from: "00:00", to: "07:00" } ])
    expect(json.dig(:data, :empty_rates)).to eq([])
  end

  it "locks and unlocks, and only an Admin unlocks" do
    post api_v1_pay_rate_plans_path, params: body.merge(lock: true), as: :json
    id = json.dig(:data, :id)
    expect(json[:data]).to include(locked: true, locked_by: { id: finance.id, name: "Marcus Lim" })

    patch api_v1_pay_rate_plan_path(id), params: body(name: "Changed"), as: :json
    expect(json.dig(:error, :message)).to eq("Standard is locked. Ask an Admin to unlock it")
    post unlock_api_v1_pay_rate_plan_path(id)
    expect(response).to have_http_status(:forbidden)

    sign_in_as(create(:user, :admin, company:))
    post unlock_api_v1_pay_rate_plan_path(id)
    expect(json[:data]).to include(locked: false)
    delete api_v1_pay_rate_plan_path(id)
    expect(response).to have_http_status(:no_content)
  end

  it "is hidden without the hr permission" do
    sign_in_as(create(:user, company:, permissions: %w[vehicles]))
    get api_v1_pay_rate_plans_path
    expect(response).to have_http_status(:forbidden)
  end
end
