require "rails_helper"

# Fleet > Vehicle Types (counts, Request a New Type, Convoy Admin decisions) and Bus Attendants.
RSpec.describe "Vehicle types page and attendants" do
  let(:company) { create(:company, name: "SimpleDrive") }
  let(:admin) { create(:user, :admin, company:) }
  let!(:minibus) { create(:vehicle_type, key: "minibus_13", name: "Minibus", seats: 13) }

  before do
    within_tenant(company) do
      create(:vehicle, seats: 13)
      create(:vehicle, seats: 13, operator: create(:operator))
      create(:vehicle, seats: 45)
    end
  end

  it "counts own and operator buses by their type (picked, else suggested from seats), with the tyre layouts" do
    sign_in_as(admin)
    get api_v1_vehicle_types_path
    # The 45-seater: no type that big, so the biggest one listed is suggested (prototype vtSuggest).
    expect(json[:data].first).to include(key: "minibus_13", own_count: 2, operator_count: 1, custom: false,
                                         tyre_text: "2 axles, 1 tyre each side (4 tyres)", enabled: true)
    expect(json.dig(:meta, :tyre_layouts)).to include("1-2": "2 axles, front 1 and rear 2 each side (6 tyres)")
  end

  it "shows ranges and VIP layouts, and counts a bus by its picked type, even one turned off" do
    range = create(:vehicle_type, key: "mb11", name: "Minibus", seats: 11, min_seats: 9, position: 1)
    vip = create(:vehicle_type, key: "mpvv", name: "MPV VIP", seats: 6, vip: true, position: 2)
    within_tenant(company) do
      create(:vehicle, seats: 10)
      create(:vehicle, seats: 13, vehicle_type: vip)
      DisabledVehicleType.create!(vehicle_type: vip)
    end
    sign_in_as(admin)
    get api_v1_vehicle_types_path
    rows = json[:data].index_by { it[:key] }
    expect(rows["mb11"]).to include(seats: 11, min_seats: 9, vip: false, seats_text: "9–11 seats", label: "Minibus | 9–11 seats",
                                    short: "Minibus 9–11 seats", own_count: 1)
    expect(rows["mpvv"]).to include(vip: true, enabled: false, own_count: 1, short: "MPV VIP 6 seats")
    expect(rows["minibus_13"]).to include(own_count: 2)
    expect(range.reload.label).to eq("Minibus | 9–11 seats")
  end

  it "lets Convoy Admin add a custom range or VIP type, refusing a fewest above the seats, and keeps a type picked on buses" do
    sign_in_as(create(:user, :convoy_admin))
    post api_v1_vehicle_types_path, params: { vehicle_type: { key: "lux_25", name: "Luxury Coach", seats: 25, min_seats: 30 } }, as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(json.dig(:error, :details, :min_seats)).to match([ a_string_ending_with("must be below the seats. Enter a smaller number") ])

    post api_v1_vehicle_types_path, params: { vehicle_type: { key: "lux_25", name: "Luxury Coach", seats: 25, min_seats: 20, vip: true } }, as: :json
    expect(json[:data]).to include(min_seats: 20, vip: true, custom: true, label: "Luxury Coach | 20–25 seats")
    lux = VehicleType.find(json.dig(:data, :id))
    within_tenant(company) { create(:vehicle, seats: 25, vehicle_type: lux) }
    delete api_v1_vehicle_type_path(lux)
    expect(json.dig(:error, :message)).to eq("Luxury Coach is picked on buses, so it can't be removed. Pick another type on those buses first")
  end

  it "sends a request that Convoy adds for every company, or declines" do
    sign_in_as(admin)
    post api_v1_vehicle_type_requests_path, params: { vehicle_type_request: { name: "minibus", seats: 13 } }, as: :json
    expect(json.dig(:error, :details, :name)).to eq([ "Minibus 13 seats is already listed. Turn it on above" ])

    post api_v1_vehicle_type_requests_path, params: { vehicle_type_request: { name: "Luxury Coach", seats: 27, reason: "VIP client" } }, as: :json
    expect(json[:data]).to include(status: "pending", status_label: "Waiting for Convoy", requested_by: admin.name, company: { id: company.id, name: "SimpleDrive" })
    lux = json.dig(:data, :id)
    post api_v1_vehicle_type_requests_path, params: { vehicle_type_request: { name: "Party Bus", seats: 30 } }, as: :json
    party = json.dig(:data, :id)

    patch approve_api_v1_vehicle_type_request_path(lux)
    expect(response).to have_http_status(:forbidden)

    other = create(:company)
    VehicleTypeRequest.create!(company: other, name: "Other", seats: 5)

    sign_in_as(create(:user, :convoy_admin))
    get api_v1_vehicle_type_requests_path
    expect(json[:data].size).to eq(3)

    patch approve_api_v1_vehicle_type_request_path(lux), params: { tyre_layout: "1-2" }, as: :json
    expect(json[:data]).to include(status: "added", status_label: "Added")
    type = VehicleType.find(json.dig(:data, :vehicle_type_id))
    expect(type).to have_attributes(key: "luxury_coach_27", name: "Luxury Coach", seats: 27, custom: true, tyre_layout: "1-2")

    patch decline_api_v1_vehicle_type_request_path(party)
    expect(json[:data][:status]).to eq("declined")

    delete api_v1_vehicle_type_path(minibus)
    expect(json.dig(:error, :message)).to eq("Minibus is a built-in type and can't be removed. Companies turn it off instead")
    delete api_v1_vehicle_type_path(type)
    expect(response).to have_http_status(:no_content)

    sign_in_as(admin)
    get api_v1_vehicle_type_requests_path
    expect(json[:data].pluck(:name)).to eq([ "Party Bus", "Luxury Coach" ])
  end

  it "keeps bus attendants with contact and notes" do
    sign_in_as(admin)
    post api_v1_attendants_path, params: { attendant: { name: "Mdm Rosnah", phone: "+65 9111 2233", notes: "Bedok, Malay" } }, as: :json
    id = json.dig(:data, :id)
    patch api_v1_attendant_path(id), params: { attendant: { notes: "Bedok, Malay, Tamil" } }, as: :json
    expect(json[:data]).to include(name: "Mdm Rosnah", notes: "Bedok, Malay, Tamil")
    delete api_v1_attendant_path(id)
    get api_v1_attendants_path
    expect(json[:data]).to be_empty
  end

  describe "turning a type on or off" do
    it "writes a DisabledVehicleType row for the company and takes it away again" do
      sign_in_as(admin)
      patch toggle_api_v1_vehicle_type_path(minibus), params: { enabled: false }, as: :json
      expect(response).to have_http_status(:ok)
      expect(json[:data]).to include(key: "minibus_13", enabled: false)
      within_tenant(company) { expect(DisabledVehicleType.pluck(:vehicle_type_id)).to eq([ minibus.id ]) }
      patch toggle_api_v1_vehicle_type_path(minibus), params: { enabled: false }, as: :json # again: still one row
      within_tenant(company) { expect(DisabledVehicleType.count).to eq(1) }
      get api_v1_vehicle_types_path
      expect(json[:data].first).to include(key: "minibus_13", enabled: false)

      patch toggle_api_v1_vehicle_type_path(minibus), params: { enabled: true }, as: :json
      expect(json[:data]).to include(enabled: true)
      within_tenant(company) { expect(DisabledVehicleType.count).to eq(0) }
    end

    it "keeps the choice to the company: another company still sees the type on" do
      sign_in_as(admin)
      patch toggle_api_v1_vehicle_type_path(minibus), params: { enabled: false }, as: :json
      sign_in_as(create(:user, :admin, company: create(:company)))
      get api_v1_vehicle_types_path
      expect(json[:data].find { it[:key] == "minibus_13" }).to include(enabled: true)
    end

    it "needs an Admin or owner of a company, and the enabled flag" do
      sign_in_as(create(:user, company:, permissions: %w[vehicles]))
      patch toggle_api_v1_vehicle_type_path(minibus), params: { enabled: false }, as: :json
      expect(response).to have_http_status(:forbidden)

      sign_in_as(create(:user, :convoy_admin))
      patch toggle_api_v1_vehicle_type_path(minibus), params: { enabled: false }, as: :json
      expect(response).to have_http_status(:forbidden)

      sign_in_as(admin)
      patch toggle_api_v1_vehicle_type_path(minibus), as: :json
      expect(response).to have_http_status(:bad_request).or have_http_status(:unprocessable_content)
      patch toggle_api_v1_vehicle_type_path(0), params: { enabled: false }, as: :json
      expect(response).to have_http_status(:not_found)
      within_tenant(company) { expect(DisabledVehicleType.count).to eq(0) }
    end
  end
end
