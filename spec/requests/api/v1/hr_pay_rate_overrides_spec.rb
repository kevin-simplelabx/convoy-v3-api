require "rails_helper"

# HR > Drivers > Pay Rate Override (V5-E1): reasons, one at a time, End Now, legacy rows, the missing-rate warning, Earnings
# lines marked when the override set the rate (frozen on Confirm), and the Audit Log.
RSpec.describe "HR pay rate overrides" do
  let(:company) { create(:company) }
  let!(:data) do
    within_tenant(company) do
      van = create(:vehicle_type, name: "Van", seats: 13)
      coach = create(:vehicle_type, name: "Coach", seats: 45)
      decker = create(:vehicle_type, name: "Double Decker", seats: 89)
      plan = PayRatePlan.create!(name: "Standard")
      period = plan.periods.create!(name: "All Day", days: PayRatePeriod::DAYS)
      period.ranges.create!(start_time: "00:00", end_time: "23:59")
      period.rates.create!(vehicle_type: van, per_trip: 14, per_hour: 10)
      period.rates.create!(vehicle_type: coach, per_trip: 20, per_hour: 12)
      PayScheme.create!(name: "Basic + Trips", rate_plan: plan, basic_salary: 0, is_default: true)
      eric = create(:driver, name: "Eric Pang")
      bus = create(:vehicle, plate: "PD1234A", seats: 13)
      bus.driver_schedules.create!(driver: eric, starts_on: Date.new(2026, 10, 1))
      trip = create(:trip, title: "Office Shuttle")
      run = ->(day) do
        date = Date.new(2026, 10, day)
        TripOccurrence.create!(trip:, date:, start_time: 480, end_time: 540, starts_at: date.in_time_zone.change(hour: 8), ends_at: date.in_time_zone.change(hour: 9),
                               started_at: date.in_time_zone.change(hour: 8), ended_at: date.in_time_zone.change(hour: 9),
                               kind: "ad_hoc", trip_label: "T-#{day}", vehicle: bus, driver: eric, trip_value: 1, run_key: "r#{day}", slot_no: 480)
      end
      { van:, coach:, decker:, eric:, runs: [ run.(5), run.(6) ] }
    end
  end
  let(:eric) { data[:eric] }
  let(:user) { create(:user, :admin, company:, name: "Marcus Lim") }

  before do
    travel_to Time.zone.local(2026, 11, 2, 9, 0)
    sign_in_as(user)
  end

  def add(**attrs) = post(rate_overrides_api_v1_pay_driver_path(eric), params: { rate_override: attrs }, as: :json)
  def change(id, **attrs) = patch(rate_override_api_v1_pay_driver_path(eric, override_id: id), params: { rate_override: attrs }, as: :json)
  def end_now(id) = post(end_rate_override_api_v1_pay_driver_path(eric, override_id: id))
  def overrides = json.dig(:data, :rate_overrides)

  it "needs a reason, and a note for Other" do
    get api_v1_pay_driver_path(eric)
    expect(json[:data]).to include(rate_overrides: [], next_override_start: "2026-11-02", override_today: nil, vehicle_type: { id: data[:van].id, name: "Van" })

    add(vehicle_type_id: data[:coach].id, mode: "as")
    expect(response).to have_http_status(:unprocessable_content)
    expect(json.dig(:error, :details, :reason)).to eq([ "Pick why this driver has a different rate, so others can see the reason" ])

    add(vehicle_type_id: data[:coach].id, mode: "as", reason: "other", note: "  ")
    expect(json.dig(:error, :details, :note)).to eq([ "Write the note. The reason is Other, so say what it is" ])

    add(vehicle_type_id: data[:coach].id, mode: "nope", reason: "shop")
    expect(json.dig(:error, :details, :mode)).to eq([ "Pick how the rate applies: as it is or as a minimum" ])

    add(vehicle_type_id: data[:coach].id, mode: "as", reason: "shop")
    expect(response).to have_http_status(:created)
    expect(overrides.first).to include(mode: "as", vehicle_type: { id: data[:coach].id, name: "Coach" }, reason: "shop", reason_label: "Bus in the workshop",
                                       legacy: false, needs_reason: false, starts_on: "2026-11-02", ends_on: nil, tag: "current", can_end_now: true,
                                       set_by: "Marcus Lim", missing_rate: nil, warning: nil)
    expect(json[:data]).to include(override_today: hash_including(mode: "as", vehicle_type: { id: data[:coach].id, name: "Coach" }), next_override_start: "2026-11-03")
  end

  it "keeps one at a time: the next starts the day after, the one before ends, same start refused" do
    add(vehicle_type_id: data[:coach].id, mode: "as", reason: "shop")
    add(vehicle_type_id: data[:coach].id, mode: "min", reason: "grade")
    expect(overrides.map { |o| o.slice(:mode, :starts_on, :ends_on) }).to eq([ { mode: "min", starts_on: "2026-11-03", ends_on: nil },
                                                                               { mode: "as", starts_on: "2026-11-02", ends_on: "2026-11-02" } ])

    add(vehicle_type_id: data[:coach].id, mode: "as", reason: "relief", starts_on: "2026-11-03")
    expect(json[:error]).to include(code: "same_start", message: "Another assignment already starts on 03/11/2026. Only one can apply on a day")

    add(vehicle_type_id: data[:coach].id, mode: "as", reason: "relief", starts_on: "2026-09-01")
    expect(json.dig(:error, :details, :starts_on)).to eq([ "Starts on can go back up to 1 month, to 02/10/2026" ])
  end

  it "ends a current override yesterday and an upcoming one on its start day" do
    add(vehicle_type_id: data[:coach].id, mode: "as", reason: "shop", starts_on: "2026-10-20", ends_on: "2026-10-31")
    past = overrides.first[:id]
    expect(overrides.first).to include(tag: "ended", can_end_now: false)
    end_now(past)
    expect(json[:error]).to include(code: "already_ended")

    add(vehicle_type_id: data[:coach].id, mode: "as", reason: "swap", starts_on: "2026-10-25")
    end_now(overrides.first[:id])
    expect(overrides.first).to include(starts_on: "2026-10-25", ends_on: "2026-11-01", tag: "ended", can_end_now: false)

    # An upcoming one has not started: no End Now (edit or remove it).
    add(vehicle_type_id: data[:coach].id, mode: "min", reason: "grade", starts_on: "2026-11-05")
    expect(overrides.first).to include(tag: "upcoming", can_end_now: false)
    end_now(overrides.first[:id])
    expect(json[:error]).to include(code: "not_started")
    get api_v1_pay_driver_path(eric)
    delete rate_override_api_v1_pay_driver_path(eric, override_id: overrides.first[:id])
    expect(response).to have_http_status(:ok)
    expect(overrides.size).to eq(2)
  end

  it "keeps an ended override as a read-only log (422 ended on change and delete)" do
    add(vehicle_type_id: data[:coach].id, mode: "as", reason: "shop", starts_on: "2026-10-20", ends_on: "2026-10-31")
    past = overrides.first
    expect(past).to include(tag: "ended", can_edit: false, can_end_now: false)

    change(past[:id], reason: "relief")
    expect(response).to have_http_status(:unprocessable_content)
    expect(json[:error]).to include(code: "ended", message: "This one has ended and can't be changed. Use Duplicate to start a new one.")
    delete rate_override_api_v1_pay_driver_path(eric, override_id: past[:id])
    expect(json.dig(:error, :code)).to eq("ended")
    expect(DriverPayRateOverride.unscoped.find(past[:id])).to be_present

    add(vehicle_type_id: data[:coach].id, mode: "min", reason: "grade", starts_on: "2026-11-02", ends_on: "2026-11-02") # ends today: still editable
    expect(overrides.first).to include(tag: "current", can_edit: true, can_end_now: true)
    change(overrides.first[:id], reason: "relief")
    expect(response).to have_http_status(:ok)
  end

  it "keeps legacy rows valid with no reason, and warns when the rate plan has no rate for the type" do
    row = within_tenant(company) { DriverPayRateOverride.create!(driver: eric, vehicle_type: data[:decker], mode: "as", legacy: true, starts_on: Date.new(2026, 10, 10)) }
    get api_v1_pay_driver_path(eric)
    expect(overrides.first).to include(legacy: true, reason: nil, needs_reason: true, set_by: nil,
                                       missing_rate: { plan: hash_including(name: "Standard"), scheme: hash_including(name: "Basic + Trips"),
                                                       vehicle_type: { id: data[:decker].id, name: "Double Decker" } },
                                       warning: "Rate plan Standard of Basic + Trips has no rates for Double Decker, so these jobs are paid S$0")
    expect(json[:data][:warning]).to eq("Rate plan Standard of Basic + Trips has no rates for Double Decker, so these jobs are paid S$0")

    change(row.id, vehicle_type_id: data[:coach].id)
    expect(overrides.first).to include(vehicle_type: hash_including(name: "Coach"), warning: nil, set_by: "Marcus Lim")

    change(row.id, reason: "other")
    expect(json.dig(:error, :details, :note)).to eq([ "Write the note. The reason is Other, so say what it is" ])
    change(row.id, reason: "other", note: "Agreed with the union")
    expect(overrides.first).to include(reason: "other", note: "Agreed with the union", needs_reason: false)
  end

  it "pays Earnings by the override and marks the runs it changed, frozen on Confirm" do
    add(vehicle_type_id: data[:coach].id, mode: "min", reason: "grade", starts_on: "2026-10-06")
    id = overrides.first[:id]
    get api_v1_pay_earning_path(eric), params: { month: "2026-10" }
    expect(json.dig(:data, :runs).map { |r| [ r[:amount], r[:rate_from] ] })
      .to eq([ [ "14.0", nil ], [ "20.0", { kind: "min", vehicle_type: { id: data[:coach].id, name: "Coach" } } ] ])

    post api_v1_pay_earning_confirm_path(eric), params: { month: "2026-10" }
    change(id, mode: "as", vehicle_type_id: data[:van].id)
    get api_v1_pay_earning_path(eric), params: { month: "2026-10" }
    expect(json.dig(:data, :runs).map { |r| [ r[:amount], r[:rate_from] ] })
      .to eq([ [ "14.0", nil ], [ "20.0", { kind: "min", vehicle_type: { id: nil, name: "Coach" } } ] ])
  end

  it "records each change in the Audit Log" do
    add(vehicle_type_id: data[:coach].id, mode: "as", reason: "shop", starts_on: "2026-10-20")
    id = overrides.first[:id]
    change(id, reason: "relief")
    end_now(id)

    get api_v1_pay_audit_log_path, params: { item: "driver_assignment" }
    expect(json[:data].map { |e| [ e[:action], e[:name], e[:details] ] }).to eq([
      [ "update", "Eric Pang", "Ended the override on 01/11/2026" ],
      [ "update", "Eric Pang", "Reason: Relief or standby driver" ],
      [ "create", "Eric Pang", "Added a pay rate override from 20/10/2026: Paid as Coach, Bus in the workshop" ]
    ])
  end

  it "needs the hr permission to change" do
    sign_in_as(create(:user, company:, permissions: %w[vehicles]))
    add(vehicle_type_id: data[:coach].id, mode: "as", reason: "shop")
    expect(response).to have_http_status(:forbidden)
  end
end
