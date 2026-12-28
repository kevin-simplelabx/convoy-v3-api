require "rails_helper"

# HR > Rate Plans: save the whole plan, order = priority, overlaps, rate lookup (overnight, PH), coverage, lock / unlock,
# permissions.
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
                     { name: "Weekend and PH", days: %w[sat sun ph], ranges: [ { start_time: "00:00", end_time: "23:59" } ],
                       rates: [ { vehicle_type_id: types[:van].id, per_trip: 18 } ] }
                   ] }.merge(over) }
  end

  before { sign_in_as(finance) }

  # The note's case: Peak runs on into Sunday and is above it.
  def overlapping
    van = types[:van].id
    [ { name: "Peak", days: %w[mon tue wed thu fri sat], ranges: [ { start_time: "19:00", end_time: "06:00" } ], rates: [ { vehicle_type_id: van, per_trip: 10 } ] },
      { name: "Sunday", days: %w[sun], ranges: [ { start_time: "00:00", end_time: "23:59" } ], rates: [ { vehicle_type_id: van, per_trip: 20 } ] } ]
  end

  def sunday_2am(id) = within_tenant(company) { Pay::RateLookup.new(PayRatePlan.find(id)).rate(Date.new(2026, 11, 1), 120, types[:van].id)[:per_trip] }
  def resend(plan) = plan[:periods].map { |p| p.slice(:id, :name, :days, :col, :rates).merge(ranges: p[:ranges].map { it.slice(:start_time, :end_time) }) }

  it "pays the first period in order, and Use / Keep marks the overlap as checked until its times change" do
    post api_v1_pay_rate_plans_path, params: body(periods: overlapping), as: :json
    plan = json[:data]
    peak, sunday = plan[:periods].pluck(:id)
    expect(json[:meta]).to eq(message: "Saved Standard. Check the overlaps shown")
    expect(plan[:priority][:order].map { it.slice(:period_id, :name, :col, :days_text, :never_used) }).to eq(
      [ { period_id: peak, name: "Peak", col: 0, days_text: "Mon to Sat", never_used: false }, { period_id: sunday, name: "Sunday", col: 1, days_text: "Sun", never_used: false } ]
    )
    expect(plan[:priority][:overlaps]).to eq([ { used_id: peak, used_position: 0, other_id: sunday, other_position: 1, checked: false,
                                                 text: "Peak and Sunday both cover Sun 12:00\u00a0AM to 6:00\u00a0AM. Peak is used",
                                                 times: [ { days: %w[sun], from: "00:00", to: "06:00" } ] } ])
    expect(sunday_2am(plan[:id])).to eq(10)

    post check_overlap_api_v1_pay_rate_plan_path(plan[:id]), params: { used_id: peak, other_id: sunday, keep: "other" }, as: :json
    expect(json[:data][:periods].map { it.values_at(:id, :col) }).to eq([ [ sunday, 1 ], [ peak, 0 ] ])
    expect(json[:data][:priority]).to include(unchecked_overlaps: 0, overlaps: [ hash_including(used_id: sunday, other_id: peak, checked: true) ])
    expect(sunday_2am(plan[:id])).to eq(20)
    get api_v1_pay_audit_log_path
    expect(json[:data].first).to include(details: "Sunday moved above Peak. Priority: Sunday, Peak")

    post check_overlap_api_v1_pay_rate_plan_path(plan[:id]), params: { used_id: peak, other_id: sunday, keep: "used" }, as: :json
    expect(json[:error]).to include(code: "not_overlapping")

    get api_v1_pay_rate_plan_path(plan[:id])
    periods = resend(json[:data])
    patch api_v1_pay_rate_plan_path(plan[:id]), params: body(periods:), as: :json
    expect(json[:meta]).to eq(message: "Saved Standard")
    expect(json[:data][:periods].pluck(:id)).to eq([ sunday, peak ])

    periods.last[:ranges] = [ { start_time: "19:00", end_time: "05:00" } ]
    patch api_v1_pay_rate_plan_path(plan[:id]), params: body(periods:), as: :json
    expect(json[:data][:priority][:overlaps].pluck(:checked)).to eq([ false ])
  end

  it "keeps ids and colours when periods move, puts a new colour on a new one and logs the order" do
    post api_v1_pay_rate_plans_path, params: body, as: :json
    plan = json[:data]
    day, night, weekend = resend(plan)
    extra = overlapping.last.merge(name: "Sunday")
    patch api_v1_pay_rate_plan_path(plan[:id]), params: body(periods: [ weekend, day, night, extra ], checked_overlaps: [ { used_position: 0, other_position: 2 } ]), as: :json
    expect(json[:data][:periods].map { it.values_at(:name, :position, :col) }).to eq([ [ "Weekend and PH", 0, 2 ], [ "Day", 1, 0 ], [ "Night", 2, 1 ], [ "Sunday", 3, 3 ] ])
    expect(json[:data][:periods].first(3).pluck(:id)).to eq([ weekend, day, night ].pluck(:id))
    expect(json[:data][:priority][:order].last).to include(name: "Sunday", never_used: true)
    expect(json[:data][:priority][:overlaps].map { it.values_at(:used_position, :other_position, :checked) }).to contain_exactly([ 0, 2, true ], [ 0, 3, false ])
    get api_v1_pay_audit_log_path
    expect(json[:data].first[:details]).to eq("Saved: 4 periods, 1 vehicle type. Priority: Weekend and PH, Day, Night, Sunday")

    patch api_v1_pay_rate_plan_path(plan[:id]), params: body(periods: [ day, weekend ]), as: :json
    expect(json[:data][:periods].pluck(:id)).to eq([ day[:id], weekend[:id] ])
    expect(within_tenant(company) { RatePeriodCheck.count }).to eq(0)
  end

  it "shows Priority and Coverage while editing, without saving" do
    post api_v1_pay_rate_plans_path, params: body(periods: overlapping), as: :json
    plan = json[:data]
    peak, sunday = resend(plan)
    post check_api_v1_pay_rate_plans_path, params: body(periods: [ sunday, peak, { name: "", days: [], ranges: [ { start_time: "", end_time: "" } ] } ],
                                                        checked_overlaps: [ { used_position: 0, other_position: 1 } ]).merge(id: plan[:id]), as: :json
    priority = json.dig(:data, :priority)
    expect(priority[:order].map { it.values_at(:period_id, :name, :days_text, :col) }).to eq([ [ sunday[:id], "Sunday", "Sun", 1 ], [ peak[:id], "Peak", "Mon to Sat", 0 ], [ nil, "Period 3", "No days picked", 2 ] ])
    expect(priority[:overlaps].map { it.values_at(:used_position, :other_position, :checked) }).to eq([ [ 0, 1, true ] ])
    expect(priority[:gaps].first).to eq(day: "mon", from: "00:00", to: "19:00")
    expect(priority[:coverage].last).to eq(day: "ph", spans: [ { from: "00:00", to: "24:00", period_id: nil, position: nil } ])
    get api_v1_pay_rate_plan_path(plan[:id])
    expect(json[:data][:periods].pluck(:name)).to eq(%w[Peak Sunday])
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
    expect(json[:meta]).to eq(message: "Saved and locked Standard. Check the overlaps shown")
    expect(json[:data]).to include(locked: true, locked_by: { id: finance.id, name: "Marcus Lim" })

    periods = json[:data][:periods]
    patch api_v1_pay_rate_plan_path(id), params: body(name: "Changed"), as: :json
    expect(json.dig(:error, :message)).to eq("Standard is locked. Ask an Admin to unlock it")
    post check_overlap_api_v1_pay_rate_plan_path(id), params: { used_id: periods[1][:id], other_id: periods[2][:id], keep: "other" }, as: :json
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
