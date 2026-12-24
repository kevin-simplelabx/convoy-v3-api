require "rails_helper"

# V4-B3: a client's Contacts (and a main contractor's customers' contacts), sites of a customer, and the trip form's
# "Save to Contacts".
RSpec.describe "Client contacts" do
  let(:company) { create(:company) }
  let(:other) { create(:company) }
  let!(:f) do
    within_tenant(company) do
      eastern = create(:client, name: "Eastern Coaches", kind: :transport_company)
      { eastern:, mapletree: eastern.end_customers.create!(name: "Mapletree", managed: false), nyp: eastern.end_customers.create!(name: "NYP", managed: false),
        google: create(:client, name: "Google"), type: create(:vehicle_type), bus: create(:vehicle) }
    end
  end

  before { sign_in_as(create(:user, :admin, company:)) }

  def add(client, **attrs) = post(api_v1_client_contacts_path(client), params: { client_contact: attrs }, as: :json)

  it "adds, lists, edits and deletes contacts of a client and of its customers" do
    add(f[:eastern], name: " Mr  Goh ", role: "Ops", phone: "6345 6789", email: "Goh@Eastern.SG")
    expect(response).to have_http_status(:created), json.inspect
    expect(json[:data]).to include(name: "Mr Goh", phone: "+6563456789", email: "goh@eastern.sg", client_end_customer_id: nil, phone_display: "+65 6345 6789")
    goh = json.dig(:data, :id)
    add(f[:eastern], name: "Grace", client_end_customer_id: f[:mapletree].id, phone: "+65 9123 4567")
    add(f[:eastern], name: "Ben", client_end_customer_id: f[:nyp].id)

    get api_v1_client_contacts_path(f[:eastern])
    expect(json[:data].pluck(:name)).to eq(%w[Ben Grace Mr\ Goh])
    get api_v1_client_contacts_path(f[:eastern], end_customer_id: f[:mapletree].id)
    expect(json[:data].pluck(:name)).to eq([ "Grace" ])
    get api_v1_client_contacts_path(f[:eastern], end_customer_id: "none")
    expect(json[:data].pluck(:name)).to eq([ "Mr Goh" ])

    patch api_v1_client_contact_path(f[:eastern], goh), params: { client_contact: { role: "Main contractor contact" } }, as: :json
    expect(json.dig(:data, :role)).to eq("Main contractor contact")
    delete api_v1_client_contact_path(f[:eastern], goh)
    expect(response).to have_http_status(:no_content)
    get api_v1_client_contacts_path(f[:eastern])
    expect(json[:data].pluck(:name)).to eq(%w[Ben Grace])
  end

  it "checks the name, phone, email and that the customer is the client's own" do
    add(f[:google], name: "", phone: "12", email: "nope")
    expect(response).to have_http_status(:unprocessable_content)
    expect(json.dig(:error, :details).keys).to contain_exactly(:name, :phone, :email)
    add(f[:google], name: "Anna", client_end_customer_id: f[:mapletree].id)
    expect(response).to have_http_status(:unprocessable_content)
    expect(json.dig(:error, :details, :client_end_customer)).to eq([ "The End Customer is not one of this client's. Pick one from the list" ])
  end

  it "keeps contacts to the company and the Convoy Admin view-only" do
    foreign = within_tenant(other) { create(:client) }
    get api_v1_client_contacts_path(foreign)
    expect(response).to have_http_status(:not_found)
    sign_in_as(create(:user, :convoy_admin))
    patch api_v1_session_path, params: { company_id: company.id }, as: :json
    get api_v1_client_contacts_path(f[:google])
    expect(response).to have_http_status(:ok)
    add(f[:google], name: "Anna")
    expect(response).to have_http_status(:forbidden)
  end

  it "lists a customer's sites with the filter, and refuses another client's customer" do
    post api_v1_client_sites_path(f[:eastern]), params: { client_site: { name: "Mapletree Business City", client_end_customer_id: f[:mapletree].id } }, as: :json
    expect(json.dig(:data, :client_end_customer_id)).to eq(f[:mapletree].id)
    post api_v1_client_sites_path(f[:eastern]), params: { client_site: { name: "Eastern Depot" } }, as: :json
    get api_v1_client_sites_path(f[:eastern], end_customer_id: f[:mapletree].id)
    expect(json[:data].pluck(:name)).to eq([ "Mapletree Business City" ])
    get api_v1_client_sites_path(f[:eastern], end_customer_id: "none")
    expect(json[:data].pluck(:name)).to eq([ "Eastern Depot" ])
    post api_v1_client_sites_path(f[:google]), params: { client_site: { name: "Wrong", client_end_customer_id: f[:mapletree].id } }, as: :json
    expect(response).to have_http_status(:unprocessable_content)
  end

  describe "Save to Contacts on the trip" do
    def trip(**extra)
      { kind: "ad_hoc", client_id: f[:eastern].id, starts_on: "2026-11-02", start_time: "08:00", end_time: "09:15", pax: 5,
        stops_attributes: [ { position: 0, name: "A", use: "pu" }, { position: 1, name: "B", use: "do" } ],
        vehicle_requirements_attributes: [ { vehicle_type_id: f[:type].id, count: 1 } ],
        vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: f[:bus].id } ] }.merge(extra)
    end

    it "saves the main contractor contact to the client and the requestor to the customer" do
      post api_v1_trips_path, params: { trip: trip(contractor_contact_name: "Mr Goh", contractor_contact_phone: "63456789"), save_contact: { kind: "contractor" } }, as: :json
      expect(response).to have_http_status(:created), json.inspect
      expect(json[:meta][:contact]).to include(name: "Mr Goh", role: "Main contractor contact", client_end_customer_id: nil, phone: "+6563456789")
      expect(json.dig(:data, :contractor_contact_name)).to eq("Mr Goh") # the trip keeps its text copy

      post api_v1_trips_path, params: { trip: trip(client_end_customer_id: f[:mapletree].id, requestor_name: "Grace", requestor_phone: "91234567", requestor_email: "g@m.sg"),
                                        save_contact: { kind: "requestor" } }, as: :json
      expect(json[:meta][:contact]).to include(name: "Grace", client_end_customer_id: f[:mapletree].id, email: "g@m.sg")
      post api_v1_trips_path, params: { trip: trip(client_end_customer_id: f[:mapletree].id, requestor_name: "Grace", requestor_phone: "91234567"), save_contact: { kind: "requestor" } }, as: :json
      expect(within_tenant(company) { ClientContact.where(name: "Grace").count }).to eq(1) # saved once

      patch api_v1_trip_path(json.dig(:data, :id)), params: { trip: { guest_name: "" }, save_contact: { kind: "contact" } }, as: :json
      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig(:error, :message)).to eq("Enter the contact's name before you save it to the client")
    end
  end
end
