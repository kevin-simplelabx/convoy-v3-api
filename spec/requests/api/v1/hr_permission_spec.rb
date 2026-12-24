require "rails_helper"

# HR & Driver Pay permission (`hr`): the pay pages need it; finance alone is refused.
RSpec.describe "HR permission" do
  let(:company) { create(:company) }
  let(:routes) { %i[api_v1_pay_drivers_path api_v1_pay_schemes_path api_v1_pay_rate_plans_path api_v1_pay_bonuses_path api_v1_pay_audit_log_path] }

  it "refuses a finance-only user on the pay routes" do
    sign_in_as(create(:user, company:, permissions: %w[finance finview finset vehfin]))
    routes.each do |r|
      get public_send(r)
      expect(response).to have_http_status(:forbidden), "#{r}: #{response.status}"
    end
  end

  it "lets an hr user in" do
    sign_in_as(create(:user, company:, permissions: %w[hr]))
    routes.each do |r|
      get public_send(r)
      expect(response).to have_http_status(:ok), "#{r}: #{response.status} #{response.body.first(200)}"
    end
  end

  it "lists the hr permission and the HR Admin role, and finance roles do not get it" do
    sign_in_as(create(:user, :admin, company:))
    get roles_api_v1_users_path
    expect(json.dig(:data, :permissions)).to include(id: "hr", label: "HR & Driver Pay")
    roles = json.dig(:data, :roles)
    expect(roles.find { |r| r[:id] == "hradmin" }).to include(name: "HR Admin", tag: "Driver pay and HR matters", permissions: %w[dash hr])
    expect(roles.select { |r| r[:id].start_with?("fin") }.flat_map { |r| r[:permissions] }).not_to include("hr")
  end
end
