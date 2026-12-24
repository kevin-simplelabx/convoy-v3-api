require "rails_helper"

# A required column left empty that no validation catches answers 422 with the column, never 500.
RSpec.describe "Error handling: required columns" do
  before { sign_in_as(create(:user, :convoy_admin)) }

  it "turns a NOT NULL violation into a 422" do
    allow(DiscoverAdvertiser).to receive(:create!) { |attrs| DiscoverAdvertiser.new(attrs.merge(listing_fee: nil)).tap { it.save!(validate: false) } }
    post api_v1_discover_advertisers_path, params: { advertiser: { name: "Mandai", kind: "attr" } }
    expect(response).to have_http_status(:unprocessable_content)
    expect(json[:error]).to include(code: "invalid", message: "Enter the listing fee", details: { listing_fee: [ "can't be empty" ] },
                                    fields: [ { field: "listing_fee", code: "required", message: "Enter the listing fee" } ])
  end
end

# V8-B7: every error has fields [{ field, code, message }]; message = the first field's message; details stays.
RSpec.describe "Error handling: fields" do
  let(:company) { create(:company) }
  let(:user) { create(:user, company:, permissions: %w[vehicles]) }
  let!(:setup) do
    within_tenant(company) { { client: create(:client, name: "Google"), bus: create(:vehicle, plate: "PC8841T", seats: 23) } }
  end

  before { sign_in_as(user) }

  it "lists a model error by field with our code and a clear message, and keeps details" do
    post api_v1_vehicles_path, params: { vehicle: { plate: "PC8841T", seats: 40 } }, as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(json[:error]).to include(code: "invalid", message: "PC8841T is already used for another vehicle. Enter a different plate",
                                    fields: [ { field: "plate", code: "exists", message: "PC8841T is already used for another vehicle. Enter a different plate" } ])
    expect(json.dig(:error, :details, :plate)).to be_present
  end

  it "names a nested row by its index in the list the FE sent" do
    stops = [ { position: 0, name: "Mapletree Business City", use: "pu" }, { position: 1, name: "", use: "do" } ]
    post api_v1_trips_path, params: { trip: { kind: "ad_hoc", client_id: setup[:client].id, starts_on: "2026-11-02", start_time: "08:00",
                                              end_time: "09:15", pax: 20, stops_attributes: stops } }, as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(json).to have_error_field("stops_attributes[1].name", code: "required", message: "Enter the drop-off: the last stop on the route is empty")
  end

  it "gives a service error its field" do
    sign_in_as(create(:user, :convoy_admin))
    account = DriverAccount.create!(phone: "+6593775502", name: "Kelvin Ong", country: "SG")
    post suspend_api_v1_driver_account_path(account), params: { reason: " " }, as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(json[:error]).to include(code: "reason_required", message: "Give a reason for suspending Kelvin Ong", details: { reason: [ "can't be empty" ] },
                                    fields: [ { field: "reason", code: "reason_required", message: "Give a reason for suspending Kelvin Ong" } ])
  end

  it "answers fields: [] when no field is to blame" do
    get api_v1_vehicle_path(0)
    expect(json.dig(:error, :code)).to eq("not_found")
    expect(error_fields).to eq([])
  end
end
