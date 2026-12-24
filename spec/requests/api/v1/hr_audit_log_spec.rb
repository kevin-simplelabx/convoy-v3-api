require "rails_helper"

# HR > Audit Log: lock / unlock, saves, assignments and points from `audits`, filtered by action, item and search.
RSpec.describe "HR audit log" do
  let(:company) { create(:company) }
  let(:admin) { create(:user, :admin, company:, name: "Olivia Owner") }
  let!(:data) do
    within_tenant(company) do
      plan = PayRatePlan.create!(name: "Standard")
      scheme = PayScheme.create!(name: "Basic + Trips", rate_plan: plan, is_default: true)
      { plan:, scheme:, eric: create(:driver, name: "Eric Pang") }
    end
  end

  before do
    travel_to Time.zone.local(2026, 11, 2, 9, 0)
    sign_in_as(admin)
  end

  it "lists HR changes of the company only, newest first" do
    post lock_api_v1_pay_rate_plan_path(data[:plan])
    post unlock_api_v1_pay_rate_plan_path(data[:plan])
    post assignments_api_v1_pay_driver_path(data[:eric], kind: "schemes"), params: { assignment: { pay_scheme_id: data[:scheme].id, starts_on: "2026-11-01" } }, as: :json
    post api_v1_pay_points_driver_path(data[:eric]), params: { kind: "award", points: 20, reason: "Good conduct" }, as: :json
    within_tenant(create(:company)) { PayRatePlan.create!(name: "Elsewhere") }

    get api_v1_pay_audit_log_path
    mine = json[:data].reject { |e| e[:action] == "create" && e[:item] != "driver_assignment" }
    expect(mine.map { |e| [ e[:action], e[:item], e[:name], e[:details] ] }).to eq([
      [ "award", "points", "Eric Pang", "Awarded 20 points: Good conduct" ],
      [ "create", "driver_assignment", "Eric Pang", "Assigned a scheme from 01/11/2026" ],
      [ "unlock", "rate_plan", "Standard", nil ],
      [ "lock", "rate_plan", "Standard", nil ]
    ])
    expect(mine.first).to include(user: "Olivia Owner", item_label: "Points")
    expect(json[:data].find { |e| e[:item] == "pay_scheme" }).to include(action: "create", details: "Created")
    expect(json[:data].pluck(:name)).not_to include("Elsewhere")

    get api_v1_pay_audit_log_path, params: { action_type: "lock" }
    expect(json[:data].size).to eq(1)
    get api_v1_pay_audit_log_path, params: { q: "conduct" }
    expect(json[:data].pluck(:action)).to eq([ "award" ])
  end

  it "pages the entries, searches stored values and answers nothing for an unknown item" do
    within_tenant(company) { PayRatePlan.create!(name: "Weekend", description: "Night rates") }
    post api_v1_pay_points_driver_path(data[:eric]), params: { kind: "award", points: 20, reason: "Good conduct" }, as: :json

    get api_v1_pay_audit_log_path, params: { limit: 1, page: 2 }
    expect(json[:meta]).to include(page: 2, limit: 1)
    expect(json[:meta][:count]).to eq(json[:meta][:pages])
    expect(json[:data].size).to eq(1)

    search = lambda do |q, **params|
      get api_v1_pay_audit_log_path, params: { q:, **params }
      json[:data].pluck(:item)
    end
    expect(search.("night rates")).to eq([ "rate_plan" ])                        # a changed value
    expect(search.("eric pang")).to eq([ "points" ])                             # the driver's name
    expect(search.("Basic + Trips", item: "pay_scheme")).to eq([ "pay_scheme" ]) # the record's name
    expect(search.("olivia")).to include("points")                               # who
    expect(search.("conduct", action_type: "award")).to eq([ "points" ])         # the comment
    expect(search.("conduct", action_type: "lock")).to eq([])
    expect(search.("updated_at")).to eq([])                                      # keys are not searched

    # the action filter says in SQL what each entry says
    post lock_api_v1_pay_rate_plan_path(data[:plan])
    post unlock_api_v1_pay_rate_plan_path(data[:plan])
    post api_v1_pay_points_driver_path(data[:eric]), params: { kind: "deduct", points: 5, reason: "Late" }, as: :json
    get api_v1_pay_audit_log_path
    all = json[:data]
    Pay::AuditLog::ACTIONS.each do |action|
      get api_v1_pay_audit_log_path, params: { action_type: action }
      expect(json[:data].pluck(:id)).to eq(all.select { it[:action] == action }.pluck(:id)), action
    end

    get api_v1_pay_audit_log_path, params: { item: "xyz" }
    expect(response).to have_http_status(:ok)
    expect(json[:data]).to eq([])
    expect(json[:meta]).to include(count: 0)
  end
end
