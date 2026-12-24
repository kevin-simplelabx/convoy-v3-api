# V8-B7 pass 4: the main fleet forms name the field to blame.
require "rails_helper"

RSpec.describe "Fleet error fields" do
  let(:company) { create(:company) }
  let(:user) { create(:user, :admin, company:) }

  before { sign_in_as(user) }

  def send_json(method, path, body) = public_send(method, "/api/v1/#{path}", params: body, as: :json)

  it "names the vehicle field" do
    ActsAsTenant.with_tenant(company) { create(:vehicle, company:, plate: "PD997M") }
    send_json :post, "vehicles", { vehicle: { plate: "PD997M", ownership_type: "owned", seats: 0 } }

    expect(response).to have_http_status(:unprocessable_content)
    expect(json).to have_error_field("plate", code: "exists", message: /PD997M is already used/)
    expect(json).to have_error_field("seats", code: "greater_than")
  end

  it "names the operator's payment fields" do
    send_json :post, "operators", { operator: { name: "Hup Seng", kind: "managed", payment_method: "bank", account_number: "12" } }

    expect(json).to have_error_field("bank_id", code: "required", message: "Pick the bank")
    expect(json).to have_error_field("account_number", code: "invalid", message: /6 to 14 digits/)
    expect(json).to have_error_field("account_name", code: "required")
  end

  it "names the row of a team list" do
    send_json :put, "vehicle_teams/bulk", { teams: [ { name: "North" }, { name: "north" } ] }

    expect(json).to have_error_field("teams[1].name", message: /Two teams are named north/).first
  end

  it "names the company field of a new external vehicle" do
    send_json :post, "vehicles/external", { plate: "" }

    expect(json).to have_error_field("plate", code: "required", message: "Enter the licence plate").first
  end

  it "names the workshop visit fields" do
    bus = ActsAsTenant.with_tenant(company) { create(:vehicle, company:) }
    send_json :post, "maintenance_visits", { maintenance_visit: { vehicle_id: bus.id, kind: "service", date: "2026-12-30", start_time: "10:00", end_time: "09:00" } }

    expect(json).to have_error_field("end_time", message: /after the start time/)
    expect(json).to have_error_field("workshop_id", code: "required")
  end

  it "names the time off fields" do
    send_json :post, "driver_time_offs", { driver_time_off: { kind: "medical" } }

    expect(json).to have_error_field("driver_id", code: "required", message: "Pick the driver").first
    expect(json).to have_error_field("starts_on", code: "required")
  end

  it "names the plan settings cell" do
    send_json :patch, "fleet_plan/settings", { rates: { diesel: { s: { energy: -1 } } } }

    expect(json).to have_error_field("rates.diesel.s.energy", code: "greater_than_or_equal_to")
  end

  it "answers a badly formed date on time off with 422 on that param" do
    get "/api/v1/driver_time_offs", params: { from: "2026-13-99", to: "2026-12-30" }

    expect(response).to have_http_status(:unprocessable_content)
    expect(json).to have_error_field("from", code: "invalid")
  end
end
