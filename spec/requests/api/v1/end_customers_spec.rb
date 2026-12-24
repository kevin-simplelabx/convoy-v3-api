require "rails_helper"

# V7-R2: End Customers are clients rows with main_contractor_id (managed false until Add as Client). The old
# /clients/:id/end_customers paths answer from them; Managed Clients pickers and counts never show unmanaged rows.
RSpec.describe "End Customers as clients" do
  let(:company) { create(:company) }
  let(:user) { create(:user, :admin, company:) }
  let!(:f) do
    within_tenant(company) do
      abc = create(:client, name: "ABC Transport", kind: :transport_company)
      xyz = create(:client, name: "XYZ Transport", kind: :transport_company)
      { abc:, xyz:, google: create(:client, name: "Google"),
        shopee: abc.end_customers.create!(name: "Shopee", managed: false), type: create(:vehicle_type, name: "Coach", seats: 45) }
    end
  end

  before { sign_in_as(user) }

  def ec_path(id = nil) = id ? "#{api_v1_client_end_customers_path(f[:abc])}/#{id}" : api_v1_client_end_customers_path(f[:abc])

  it "keeps the old list shape (client_id = the main contractor) and a CL code, and hides the rows from Managed Clients" do
    post ec_path, params: { client_end_customer: { name: "F&N Foods" } }, as: :json
    expect(response).to have_http_status(:created)
    expect(json[:data]).to include(client_id: f[:abc].id, name: "F&N Foods", managed: false)
    within_tenant(company) { expect(Client.find(json.dig(:data, :id)).code).to match(/\ACL\d{5}\z/) }

    get ec_path
    expect(json[:data].pluck(:name)).to eq([ "F&N Foods", "Shopee" ])
    get api_v1_clients_path, params: { limit: 100 }
    expect(json[:data].pluck(:name)).to eq([ "ABC Transport", "Google", "XYZ Transport" ])
    get api_v1_client_path(f[:shopee])
    expect(response).to have_http_status(:not_found)
    get api_v1_client_contacts_path(f[:shopee])
    expect(response).to have_http_status(:not_found)
  end

  it "allows the same name on two main contractors' lists and next to a Managed Client, but not twice on one list" do
    post api_v1_client_end_customers_path(f[:xyz]), params: { client_end_customer: { name: "Shopee" } }, as: :json
    expect(response).to have_http_status(:created)
    post ec_path, params: { client_end_customer: { name: "google" } }, as: :json
    expect(response).to have_http_status(:created)
    post ec_path, params: { client_end_customer: { name: " shopee " } }, as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(json[:error]).to include(code: "end_customer_exists", message: "Shopee is already one of ABC Transport's End Customers. Nothing was added.")
    expect(json).to have_error_field("name", code: "end_customer_exists")
    expect(json.dig(:error, :details)).to eq(end_customer: { id: f[:shopee].id, name: "Shopee" }, client: { id: f[:abc].id, name: "ABC Transport" })

    post ec_path, params: { client_end_customer: { name: "NUS" } }, as: :json
    patch ec_path(json.dig(:data, :id)), params: { client_end_customer: { name: "SHOPEE" } }, as: :json
    expect(json.dig(:error, :message)).to eq("Shopee is already one of ABC Transport's End Customers. The name was not changed.")
  end

  it "only gives End Customers to transport companies" do
    post api_v1_client_end_customers_path(f[:google]), params: { client_end_customer: { name: "Shopee" } }, as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(json.dig(:error, :details, :main_contractor)).to eq([ "The main contractor must be a transport company client. Pick another one" ])
  end

  describe "Add as Client" do
    it "turns the row into a Managed Client that stays on the list" do
      post "#{ec_path(f[:shopee].id)}/add_as_client", as: :json
      expect(json[:data]).to include(id: f[:shopee].id, managed: true, client_id: f[:abc].id)
      get api_v1_clients_path, params: { q: { name_i_cont: "shop" } }
      expect(json[:data].pluck(:id)).to eq([ f[:shopee].id ])
      post "#{ec_path(f[:shopee].id)}/add_as_client", as: :json
      expect(json.dig(:error, :message)).to eq("Shopee is already a Managed Client. Reload the list")
    end

    it "merges into a Managed Client of the same name: tags move, the row goes, the client joins the list" do
      shopee = f[:shopee]
      within_tenant(company) do
        @own = create(:client, name: "SHOPEE")
        @trip = create(:trip, client: f[:abc], subcontracted: true, client_end_customer: shopee)
        @contact = f[:abc].contacts.create!(name: "Mei", client_end_customer: shopee)
        @site = f[:abc].sites.create!(name: "Shopee HQ", client_end_customer: shopee)
      end
      post "#{ec_path(shopee.id)}/add_as_client", as: :json
      expect(json[:data]).to include(id: @own.id, managed: true, client_id: f[:abc].id)
      within_tenant(company) do
        expect(Client.exists?(shopee.id)).to be(false)
        expect([ @trip, @contact, @site ].map { it.reload.client_end_customer_id }).to eq([ @own.id ] * 3)
        expect(@trip.client_id).to eq(f[:abc].id)
      end
      get ec_path
      expect(json[:data].pluck(:id)).to eq([ @own.id ])
    end

    it "refuses when that Managed Client is already another transport company's End Customer" do
      within_tenant(company) do
        other = f[:xyz].end_customers.create!(name: "Shopee", managed: false)
        EndCustomers::AddAsClient.call(end_customer: other)
      end
      post "#{ec_path(f[:shopee].id)}/add_as_client", as: :json
      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig(:error, :message)).to eq("Shopee is already a Managed Client as an End Customer of XYZ Transport. Rename one of them first")
    end
  end

  describe "Remove" do
    it "deletes an unused one (its contacts go, its sites lose the tag)" do
      within_tenant(company) do
        f[:abc].contacts.create!(name: "Mei", client_end_customer: f[:shopee])
        @site = f[:abc].sites.create!(name: "Shopee HQ", client_end_customer: f[:shopee])
      end
      delete ec_path(f[:shopee].id)
      expect(response).to have_http_status(:no_content)
      within_tenant(company) do
        expect(Client.exists?(f[:shopee].id)).to be(false)
        expect(ClientContact.where(name: "Mei")).to be_empty
        expect(@site.reload.client_end_customer_id).to be_nil
      end
    end

    it "discards one a trip uses (the trip keeps it) and refuses a Managed Client" do
      trip = within_tenant(company) { create(:trip, client: f[:abc], subcontracted: true, client_end_customer: f[:shopee]) }
      delete ec_path(f[:shopee].id)
      expect(response).to have_http_status(:no_content)
      within_tenant(company) { expect([ f[:shopee].reload.discarded?, trip.reload.client_end_customer_id ]).to eq([ true, f[:shopee].id ]) }
      get ec_path
      expect(json[:data]).to eq([])

      fn = within_tenant(company) { f[:abc].end_customers.create!(name: "F&N", managed: true) }
      delete ec_path(fn.id)
      expect(json.dig(:error, :message)).to eq("F&N is a Managed Client. Delete it in Managed Clients instead")
    end
  end

  it "refuses an unmanaged row as a trip's or booking's client, and another contractor's End Customer on a trip" do
    within_tenant(company) do
      trip = build(:trip, client: f[:shopee])
      expect(trip).not_to be_valid
      expect(trip.errors[:client]).to eq([ "Shopee is not in Managed Clients. Add it as a client first, then pick it here" ])
      trip = build(:trip, client: f[:xyz], subcontracted: true, client_end_customer: f[:shopee])
      expect(trip).not_to be_valid
      expect(trip.errors[:client_end_customer]).to eq([ "Shopee is not one of this client's End Customers. Pick one from the list" ])
      booking = Booking.new(client: f[:shopee])
      booking.validate
      expect(booking.errors[:client]).to eq([ "Shopee is not in Managed Clients. Add it as a client first, then pick it here" ])
    end
  end

  # R2-7: every client picker and count reads Managed Clients only.
  describe "client pickers and counts" do
    it "rate card assignments and their counts" do
      within_tenant(company) { RateCards::Save.call(card: RateCard.new, params: RateCards::Standard.params(name: "Standard Rates", types: [ f[:type] ])) }
      get api_v1_rate_card_assignments_path
      expect(json[:data].pluck(:name)).to eq([ "ABC Transport", "Google", "XYZ Transport" ])
      expect(json[:meta][:cards].first).to include(name: "Standard Rates", clients_count: 3)
    end

    it "Live Views clients, AI trip-message matching and the unconfirmed trip form" do
      within_tenant(company) do
        expect(LiveViews::Clients.call.pluck(:name)).to eq([ "Google" ])
        reader = Ai::Readers::TripMessage.new
        expect(reader.send(:match_client, "Shopee")).to be_nil
        expect(reader.send(:client_names)).not_to include("Shopee")
        record = FleetPlanUnconfirmedTrip.new(client_name: "Shopee", kind: "ad_hoc", title: "Run", seats: 10, from_text: "A", to_text: "B")
        expect(FleetPlan::UnconfirmedTripForm.call(record:, date: Date.current).dig(:trip, :client_id)).to be_nil
      end
    end
  end
end
