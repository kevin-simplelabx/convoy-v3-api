require "rails_helper"

# HR > Drivers: the scheme in force today, the bus type, dated assignments that never overlap, rate warnings.
RSpec.describe "HR drivers" do
  let(:company) { create(:company) }
  let!(:data) do
    within_tenant(company) do
      van = create(:vehicle_type, name: "Van", seats: 13)
      coach = create(:vehicle_type, name: "Coach", seats: 45)
      plan = PayRatePlan.create!(name: "Standard")
      period = plan.periods.create!(name: "All Day", days: PayRatePeriod::DAYS)
      period.ranges.create!(start_time: "00:00", end_time: "23:59")
      period.rates.create!(vehicle_type: van, per_trip: 14, per_hour: 10)
      basic = PayScheme.create!(name: "Basic + Trips", rate_plan: plan, is_default: true)
      monthly = PayScheme.create!(name: "Monthly", rate_plan: plan, scheme_type: "monthly_with_minimum")
      eric = create(:driver, name: "Eric Pang")
      bus = create(:vehicle, plate: "PD1234A", seats: 13)
      bus.driver_schedules.create!(driver: eric, starts_on: Date.new(2026, 10, 1))
      { van:, coach:, basic:, monthly:, eric: }
    end
  end
  let(:eric) { data[:eric] }

  before do
    travel_to Time.zone.local(2026, 11, 2, 9, 0)
    sign_in_as(create(:user, company:, name: "Marcus Lim", permissions: %w[hr]))
  end

  def assign(kind, **attrs) = post(assignments_api_v1_pay_driver_path(eric, kind:), params: { assignment: attrs }, as: :json)

  it "pays on the default scheme and the bus type until assigned" do
    get api_v1_pay_drivers_path
    expect(json[:data].first).to include(name: "Eric Pang", vehicle: hash_including(plate: "PD1234A"),
                                         vehicle_type: { id: data[:van].id, name: "Van" },
                                         scheme_today: { id: data[:basic].id, name: "Basic + Trips" }, warning: nil)
  end

  it "pays by the type picked on the bus, not by its seats (V6-A3)" do
    within_tenant(company) { Vehicle.find_by!(plate: "PD1234A").update!(vehicle_type: data[:coach]) }
    get api_v1_pay_drivers_path
    expect(json[:data].first).to include(vehicle_type: { id: data[:coach].id, name: "Coach" },
                                         warning: "Rate plan Standard of Basic + Trips has no rates for Coach, so these jobs are paid S$0")
  end

  it "keeps assignments from overlapping and checks dates" do
    assign("schemes", pay_scheme_id: data[:monthly].id, starts_on: "2026-09-01")
    expect(json.dig(:error, :details, :starts_on)).to eq([ "Starts on can go back up to 1 month, to 2 Oct 2026" ])

    assign("schemes", pay_scheme_id: data[:monthly].id, starts_on: "2026-10-15")
    assign("schemes", pay_scheme_id: data[:basic].id, starts_on: "2026-12-01")
    expect(json.dig(:data, :pay_schemes).map { |a| a.slice(:starts_on, :ends_on, :tag) })
      .to eq([ { starts_on: "2026-12-01", ends_on: nil, tag: "upcoming" }, { starts_on: "2026-10-15", ends_on: "2026-11-30", tag: "current" } ]) # newest first
    expect(json[:data]).to include(scheme_today: { id: data[:monthly].id, name: "Monthly" })

    id = json.dig(:data, :pay_schemes, 1, :id)
    patch assignment_api_v1_pay_driver_path(eric, kind: "schemes", assignment_id: id), params: { assignment: { ends_on: "2026-10-01" } }, as: :json
    expect(json.dig(:error, :details, :ends_on)).to eq([ "Ends on is before the start date" ])

    # Pay as Coach (no Coach rate in Standard) warns; the old vehicle_types kind is gone (Pay Rate Override, V5-E1).
    post rate_overrides_api_v1_pay_driver_path(eric), params: { rate_override: { vehicle_type_id: data[:coach].id, mode: "as", reason: "relief" } }, as: :json
    expect(json[:data]).to include(vehicle_type: { id: data[:van].id, name: "Van" },
                                   warning: "Rate plan Standard of Monthly has no rates for Coach, so these jobs are paid S$0")
    post "/api/v1/pay/drivers/#{eric.id}/vehicle_types", params: { assignment: { vehicle_type_id: data[:van].id } }, as: :json
    expect(response).to have_http_status(:not_found)
  end

  it "refuses a start date another assignment already uses" do
    assign("schemes", pay_scheme_id: data[:monthly].id, starts_on: "2026-11-02")
    expect(response).to have_http_status(:created)

    assign("schemes", pay_scheme_id: data[:basic].id, starts_on: "2026-11-02")
    expect(response).to have_http_status(:unprocessable_content)
    expect(json[:error]).to include(code: "same_start", message: "Another assignment already starts on 2 Nov 2026. Only one can apply on a day")

    assign("schemes", pay_scheme_id: data[:basic].id, starts_on: "2026-11-10")
    first_id = json.dig(:data, :pay_schemes, 1, :id)
    patch assignment_api_v1_pay_driver_path(eric, kind: "schemes", assignment_id: json.dig(:data, :pay_schemes, 0, :id)),
          params: { assignment: { starts_on: "2026-11-02" } }, as: :json
    expect(json.dig(:error, :code)).to eq("same_start")

    patch assignment_api_v1_pay_driver_path(eric, kind: "schemes", assignment_id: first_id), params: { assignment: { starts_on: "2026-11-02" } }, as: :json
    expect(response).to have_http_status(:ok) # its own date is not a clash
  end

  describe "Pay Scheme Assignments rows (V6-C1)" do
    def schemes = json.dig(:data, :pay_schemes)
    def scheme_path(id) = assignment_api_v1_pay_driver_path(eric, kind: "schemes", assignment_id: id)

    it "shows who set each row, can_edit, newest first, and the next start" do
      get api_v1_pay_driver_path(eric)
      expect(json[:data]).to include(pay_schemes: [], next_scheme_start: "2026-11-02")

      assign("schemes", pay_scheme_id: data[:monthly].id) # no start date = next_scheme_start
      expect(response).to have_http_status(:created)
      expect(schemes.first).to include(starts_on: "2026-11-02", tag: "current", set_by: "Marcus Lim", can_edit: true)
      expect(schemes.first[:set_at]).to be_present
      expect(json[:data][:next_scheme_start]).to eq("2026-11-03")

      assign("schemes", pay_scheme_id: data[:basic].id) # the day after the latest start
      expect(schemes.map { |a| a[:starts_on] }).to eq(%w[2026-11-03 2026-11-02])
    end

    it "keeps an ended row as a read-only log (422 ended on change and delete)" do
      assign("schemes", pay_scheme_id: data[:monthly].id, starts_on: "2026-10-15")
      assign("schemes", pay_scheme_id: data[:basic].id, starts_on: "2026-11-02")
      past = schemes.last
      expect(past).to include(starts_on: "2026-10-15", ends_on: "2026-11-01", tag: "ended", can_edit: false)
      expect(schemes.first).to include(can_edit: true)

      patch scheme_path(past[:id]), params: { assignment: { pay_scheme_id: data[:basic].id } }, as: :json
      expect(response).to have_http_status(:unprocessable_content)
      expect(json[:error]).to include(code: "ended", message: "This one has ended and can't be changed. Use Duplicate to start a new one.")

      delete scheme_path(past[:id])
      expect(json.dig(:error, :code)).to eq("ended")
      expect(DriverPayScheme.unscoped.find(past[:id])).to be_present

      get api_v1_pay_driver_path(eric)
      current = schemes.first[:id]
      patch scheme_path(current), params: { assignment: { pay_scheme_id: data[:monthly].id } }, as: :json
      expect(response).to have_http_status(:ok)
      expect(schemes.first).to include(set_by: "Marcus Lim")
      delete scheme_path(current)
      expect(response).to have_http_status(:ok)
    end

    it "lets a row that ends today still be changed" do
      assign("schemes", pay_scheme_id: data[:monthly].id, starts_on: "2026-10-20", ends_on: "2026-11-02")
      expect(schemes.first).to include(tag: "current", can_edit: true)
    end

    it "audits a backdated start that cuts days that already happened (Q15), not a cut from today on" do
      assign("schemes", pay_scheme_id: data[:monthly].id, starts_on: "2026-10-15")
      assign("schemes", pay_scheme_id: data[:basic].id, starts_on: "2026-11-02") # from today: the cut is not audited
      get api_v1_pay_audit_log_path, params: { item: "driver_assignment" }
      expect(json[:data].map { |e| e[:details] }).to eq([ "Assigned a scheme from 2 Nov 2026", "Assigned a scheme from 15 Oct 2026" ])

      assign("schemes", pay_scheme_id: data[:monthly].id, starts_on: "2026-10-25") # backdated: shortens the 15 Oct row
      expect(schemes.map { |a| a.slice(:starts_on, :ends_on) }.last).to eq(starts_on: "2026-10-15", ends_on: "2026-10-24")
      get api_v1_pay_audit_log_path, params: { item: "driver_assignment" }
      expect(json[:data].map { |e| e[:details] }).to include("Ends on changed to 24 Oct 2026")
    end
  end
end
