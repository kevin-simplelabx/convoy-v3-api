require "rails_helper"

# Pay::Engine with a Pay Rate Override (V5-E1): each job paid by its bus type; `as` pays the override type's rate; `min` the
# higher of the two in the same period (tie = bus); trip and disposal hours alike; shift-based overtime by the hour ignores it.
RSpec.describe Pay::Month, :tenant do
  let(:van) { create(:vehicle_type, name: "Van", seats: 13) }
  let(:coach) { create(:vehicle_type, name: "Coach", seats: 45) }
  let(:car) { create(:vehicle_type, name: "Car", seats: 4) }
  let(:plan) do
    PayRatePlan.create!(name: "Flat").tap do |p|
      period = p.periods.create!(name: "All Day", days: PayRatePeriod::DAYS)
      period.ranges.create!(start_time: "00:00", end_time: "23:59")
      period.rates.create!(vehicle_type: van, per_trip: 14, per_hour: 10)
      period.rates.create!(vehicle_type: coach, per_trip: 20, per_hour: 8)
      period.rates.create!(vehicle_type: car, per_trip: 14, per_hour: 10)
    end
  end
  let(:basic) { PayScheme.create!(name: "Basic", rate_plan: plan, basic_salary: 0) }
  let(:nov) { Date.new(2026, 11, 1) }

  def ov(type, mode) = Pay::Engine::Override.new(vehicle_type_id: type.id, mode:, name: type.name)
  def trip(ref, override: nil, type: van) = Pay::Engine::Job.new(date: Date.new(2026, 11, 3), kind: :trip, start: 420, tv: 1, vehicle_type_id: type&.id, ref:, override:)
  def hours(ref, override: nil) = Pay::Engine::Job.new(date: Date.new(2026, 11, 4), kind: :hours, start: 1020, finish: 1140, vehicle_type_id: van.id, ref:, override:)
  def month(jobs, scheme: basic) = described_class.call(month: nov, schemes: ->(_d) { scheme }, jobs:, holidays: Set.new)
  def details(r) = r.parts.first.days.values.flat_map { |d| d[:lines] }.map { |l| [ l[:detail], l[:rate_from]&.dig(:kind) ] }

  it "pays the bus type without an override, the override type with `as`" do
    r = month([ trip("bus"), trip("as", override: ov(coach, "as")), trip("none", type: nil, override: ov(coach, "as")) ])
    expect(r.job_pay).to eq("bus" => 14, "as" => 20, "none" => 20)
    expect(r.rate_from.keys).to contain_exactly("as", "none")
    expect(r.rate_from["as"]).to eq(kind: "as", vehicle_type: { id: coach.id, name: "Coach" })
    expect(details(r)).to include([ "All Day", nil ], [ "All Day | paid as Coach", "as" ])
  end

  it "pays the higher rate with `min`, and the bus on a tie (no label then)" do
    r = month([ trip("higher", override: ov(coach, "min")), trip("tie", override: ov(car, "min")) ])
    expect(r.job_pay).to eq("higher" => 20, "tie" => 14)
    expect(r.rate_from.keys).to eq([ "higher" ])
    expect(details(r)).to include([ "All Day | at least Coach", "min" ], [ "All Day", nil ])
  end

  it "compares the hourly rates for disposal hours" do
    r = month([ hours("min", override: ov(coach, "min")) ]) # coach 8 < van 10 an hour: the bus wins
    expect(r.job_pay).to eq("min" => 20)
    expect(r.rate_from).to eq({})

    r = month([ hours("as", override: ov(coach, "as")) ])
    expect(r.job_pay).to eq("as" => 16)
    expect(details(r).first).to eq([ "By the hour | All Day | paid as Coach", "as" ])
  end

  it "pays an override type the plan has no rate for S$0" do
    big = create(:vehicle_type, name: "Double Decker", seats: 89)
    expect(month([ trip("x", override: ov(big, "as")) ]).job_pay).to eq("x" => 0)
  end

  it "ignores the override for shift-based overtime paid by the hour" do
    shift = PayScheme.create!(name: "Shift", scheme_type: "shift_based", rate_plan: plan, shift_salary: 0, shift_start_time: "06:00", shift_end_time: "10:00",
                              shift_working_days: %w[mon tue wed thu fri], shift_overtime_pay_type: "hourly_rate", shift_overtime_hourly_rate: 12)
    r = month([ hours("ot", override: ov(coach, "as")) ], scheme: shift)
    expect(r.job_pay).to eq("ot" => 24)
    expect(r.rate_from).to eq({})
  end
end
