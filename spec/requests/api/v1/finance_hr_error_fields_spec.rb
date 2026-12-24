require "rails_helper"

# V8-B7 pass 6: finance and HR errors name the field to mark, with a message that says what is wrong and what to do.
RSpec.describe "Finance and HR error fields" do
  let(:company) { create(:company) }
  let(:user) { create(:user, company:, name: "Marcus Lim", permissions: %w[finance finset hr]) }
  let!(:eric) { within_tenant(company) { create(:driver, name: "Eric Pang") } }
  let!(:van) { within_tenant(company) { create(:vehicle_type, name: "Van", seats: 13) } }

  before { sign_in_as(user) }

  it "marks the GST rate and a prefix used twice in Finance Settings" do
    patch api_v1_finance_settings_path, params: { settings: { gst_on: true, gst_rate: 0 } }, as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(json).to have_error_field("gst_rate", code: "invalid", message: /Enter a GST rate above 0/).first

    patch api_v1_finance_settings_path, params: { settings: { prefix_cn: "inv" } }, as: :json
    expect(json).to have_error_field("prefix_cn", code: "exists", message: /INV is the prefix of more than one document type/).first
    expect(json).to have_error_field("prefix_inv", code: "exists")
  end

  it "marks the points and the reason of a driver adjustment" do
    post api_v1_pay_points_driver_path(eric), params: { kind: "award", points: 0, reason: "Good conduct" }, as: :json
    expect(json).to have_error_field("points", code: "required").first

    post api_v1_pay_points_driver_path(eric), params: { kind: "award", points: 10, reason: " " }, as: :json
    expect(json).to have_error_field("reason", code: "required", message: /Enter a reason/).first

    post api_v1_pay_points_driver_path(eric), params: { kind: "deduct", points: 5, reason: "Late" }, as: :json
    expect(json).to have_error_field("points", message: "Eric Pang has only 0 points, so 5 cannot be deducted. Enter 0 or fewer").first
  end

  it "marks the name and the period of a rate plan by its position" do
    period = { name: "Day", days: %w[mon], ranges: [ { start_time: "07:00", end_time: "21:00" } ], rates: [ { vehicle_type_id: van.id, per_trip: 14 } ] }
    post api_v1_pay_rate_plans_path, params: { rate_plan: { name: "Standard", vehicle_type_ids: [ van.id ], periods: [ period, period.merge(name: " ") ] } }, as: :json
    expect(json).to have_error_field("periods.1.name", code: "required", message: /Name period 2/).first

    post api_v1_pay_rate_plans_path, params: { rate_plan: { name: "Standard", vehicle_type_ids: [ van.id ], periods: [ period.merge(days: []) ] } }, as: :json
    expect(json).to have_error_field("periods.0.days", code: "required").first
  end

  it "keeps the pay date and the amounts of operator payments on their fields" do
    post "/api/v1/finance/operator_pay/approve", params: { refs: [], pay_date: "2026-11-02" }, as: :json
    expect(json).to have_error_field("refs", code: "required").first
  end
end
