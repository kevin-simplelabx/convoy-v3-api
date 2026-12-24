require "rails_helper"

# HR > Rate Plans / Pay Schemes: Use the Sample (V5-E2), a scheme needs a rate plan first.
RSpec.describe "HR pay samples" do
  let(:company) { create(:company) }
  let!(:van) { within_tenant(company) { create(:vehicle_type, name: "Van", seats: 13) } }

  before { sign_in_as(create(:user, company:, permissions: %w[hr])) }

  it "adds the sample rate plan with its priority period, and a numbered one the next time" do
    post sample_api_v1_pay_rate_plans_path
    expect(response).to have_http_status(:created), json.inspect
    plan = json[:data]
    expect(plan).to include(name: "Standard", locked: false)
    expect(plan[:periods].map { |p| p[:name] }).to eq([ "Off Peak", "Peak", "Night", "Weekend and PH" ])
    expect(plan[:periods].select { |p| p[:takes_priority] }.map { |p| p[:name] }).to eq([ "Weekend and PH" ])
    expect(plan[:priority_period_id]).to eq(plan[:periods].last[:id])

    post sample_api_v1_pay_rate_plans_path
    expect(json.dig(:data, :name)).to eq("Standard (Sample 2)")
    post sample_api_v1_pay_rate_plans_path
    expect(json.dig(:data, :name)).to eq("Standard (Sample 3)")
    expect(within_tenant(company) { PayRatePlan.kept.count }).to eq(3)
  end

  it "needs the hr permission" do
    sign_in_as(create(:user, company:, permissions: %w[finance]))
    post sample_api_v1_pay_rate_plans_path
    expect(response).to have_http_status(:forbidden)
    post sample_api_v1_pay_schemes_path
    expect(response).to have_http_status(:forbidden)
  end

  it "adds the sample rate plan first when the scheme sample finds none, and makes the scheme the default" do
    post sample_api_v1_pay_schemes_path
    expect(response).to have_http_status(:created), json.inspect
    expect(json[:data]).to include(name: "Basic + Trips", is_default: true, basic_salary: "500.0", guaranteed_amount: "2200.0")
    within_tenant(company) do
      expect(PayRatePlan.kept.pluck(:name)).to eq([ "Standard" ])
      expect(PayScheme.kept.first.rate_plan.name).to eq("Standard")
    end
  end

  it "uses the first rate plan, is not the default when one exists, and numbers a repeated name" do
    within_tenant(company) { PayRatePlan.create!(name: "Mine").tap { |p| p.plan_vehicle_types.create!(vehicle_type: van) } }
    post sample_api_v1_pay_schemes_path
    expect(json[:data]).to include(name: "Basic + Trips", is_default: true, rate_plan: hash_including(name: "Mine"))

    post sample_api_v1_pay_schemes_path
    expect(json[:data]).to include(name: "Basic + Trips (Sample 2)", is_default: false)
    expect(within_tenant(company) { PayRatePlan.kept.count }).to eq(1)
  end

  it "refuses a vehicle-type-less company with a message" do
    within_tenant(company) { VehicleType.destroy_all }
    post sample_api_v1_pay_rate_plans_path
    expect(response).to have_http_status(:unprocessable_content)
    expect(json.dig(:error, :message)).to eq("Add a vehicle type first. The sample rate plan needs at least one vehicle type to apply to")
  end

  it "refuses a scheme when the company has no rate plan" do
    post api_v1_pay_schemes_path, params: { scheme: { name: "Mine", scheme_type: "basic_plus_trips" } }, as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(json[:error]).to include(code: "no_rate_plan", message: "Add a rate plan first. A pay scheme needs one to take its rates from")
  end
end
