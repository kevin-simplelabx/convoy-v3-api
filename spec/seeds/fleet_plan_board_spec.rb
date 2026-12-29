require "rails_helper"

# V4-F2: Plan's Live board on the seeded SimpleDrive data (every trip kind, School Bus routes, operator buses, parking places
# from 99zb). The request itself runs with Bullet raising on N+1; only the seed runs without it.
RSpec.describe "Plan board on the SimpleDrive seed", type: :request do
  let(:company) { Company.find_by!(code: "SD") }
  let(:monday) { Date.new(2027, 1, 11) } # in term: School Bus routes run (21/12 is the school holidays)

  before do
    Bullet.enable = false
    travel_to(Time.zone.local(2026, 12, 15, 9, 0)) { Rails.application.load_seed }
    Bullet.enable = true
    travel_to Time.zone.local(2026, 12, 15, 9, 0)
    post api_v1_session_path, params: { email: "ops@simpledrive.sg", password: "Simple123!" }, as: :json
    integration_session.bearer_token = json.dig(:data, :token)
  end

  after { Bullet.enable = true }

  it "builds the board in a fixed number of queries, every card in a shown column, and ranks buses for a card" do
    queries = 0
    sub = ActiveSupport::Notifications.subscribe("sql.active_record") { |e| queries += 1 unless e.payload[:name].in?([ "SCHEMA", "CACHE" ]) }
    get api_v1_fleet_plan_board_path, params: { date: monday.iso8601, one_off: 1 }
    ActiveSupport::Notifications.unsubscribe(sub)
    expect(response).to have_http_status(:ok), json.inspect
    expect(queries).to be < 200 # ~166 on the seed (4 schools now): about 7 a default driver (pay scheme), ~6-9 a school (academic year + holidays), the rest fixed

    data = json[:data]
    own = ActsAsTenant.with_tenant(company) { Vehicle.kept.own.pluck(:id) }
    columns = data[:columns].map { it[:id] }
    expect(columns.first).to be_nil
    expect(columns).to include(*own)
    expect(data[:cards].map { it[:vehicle_id] }.compact - columns).to be_empty
    expect(data[:cards].map { it[:key] }.uniq.size).to eq(data[:cards].size)
    expect(data[:cards].map { it[:kind] }).to include("corporate_shuttle", "school_bus")
    expect(data[:cards].reject { it[:one_off] }).to all(include(revenue_month: be_present))
    expect(data[:totals][:revenue].to_d).to be_positive
    used = data[:columns].reject { it[:unassigned] || it[:idle] }
    expect(used.select { it[:ownership] == "own" }).to all(include(money: include(fixed: be_present, energy: be_present)))
    expect(used.map { it.dig(:money, :revenue).to_d }.sum).to eq(data[:totals][:revenue].to_d)

    shuttle = data[:cards].find { it[:kind] == "corporate_shuttle" }
    get api_v1_fleet_plan_board_fit_path, params: { date: monday.iso8601, key: shuttle[:key] }
    expect(response).to have_http_status(:ok), json.inspect
    expect(json.dig(:data, :buses).size).to eq(columns.compact.size)
    expect(json.dig(:data, :buses).count { it[:current] }).to eq(shuttle[:vehicle_id] ? 1 : 0)
  end
end
