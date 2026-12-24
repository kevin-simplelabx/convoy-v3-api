require "rails_helper"

# V7-R1: trip_parties. The trip keeps its party rows in step (main row follows client_id with a stable id, the End
# Customer row follows client_end_customer_id), party checks show on the trip's fields, the trip JSON keeps
# client_end_customer_id, Client Invoices bill the billed parties (a run once per party; with one billed party a run
# already invoiced to anyone is not offered again), Add as Client moves the party row, Live Ops matches by party.
RSpec.describe "Trip parties" do
  let(:company) { create(:company) }
  let!(:f) do
    within_tenant(company) do
      FinanceSetting.current.update!(gst_on: false)
      abc = create(:client, name: "ABC Transport", kind: :transport_company)
      fn = create(:client, name: "F&N Foods", managed: false, main_contractor: abc)
      google = create(:client, name: "Google")
      dbs = create(:client, name: "DBS")
      { abc:, fn:, google:, dbs: }
    end
  end
  let(:user) { create(:user, company:, name: "Marcus Lim", permissions: %w[finance vehicles]) }

  def run_of(trip, day, client: trip.client, **attrs)
    date = Date.new(2026, 10, day)
    TripOccurrence.create!({ trip:, client:, date:, start_time: 480, end_time: 540, starts_at: date.in_time_zone.change(hour: 8),
                             ends_at: date.in_time_zone.change(hour: 9), kind: "ad_hoc", trip_label: "T-#{day}", price: 100, run_key: "k#{day}" }.merge(attrs))
  end

  describe "rows kept by the trip" do
    it "makes the main row and the End Customer row, keeps the main row's id when the client changes, removes the End Customer" do
      within_tenant(company) do
        trip = create(:trip, client: f[:abc], subcontracted: true, client_end_customer: f[:fn])
        expect(trip.parties.reload.map { [ it.role, it.client_id, it.billed ] }).to eq([ [ "client", f[:abc].id, true ], [ "end_customer", f[:fn].id, false ] ])
        expect(Trip.find(trip.id).client_end_customer_id).to eq(f[:fn].id)

        main_id = trip.parties.first.id
        trip.update!(client: f[:google], subcontracted: false) # back to us: the End Customer goes (clear_contractor_fields)
        expect(trip.parties.reload.map { [ it.id, it.role, it.client_id ] }).to eq([ [ main_id, "client", f[:google].id ] ])
        expect(trip.reload.client_end_customer_id).to be_nil
      end
    end

    it "uses role school for a School Run we run for the school, client when sub-contracted; none for a Dry Run with no client" do
      within_tenant(company) do
        school = create(:trip, client: f[:google], kind: :school_run, direction: "to_school")
        expect(school.parties.sole.role).to eq("school")
        sub = create(:trip, client: f[:abc], kind: :school_run, direction: "to_school", subcontracted: true)
        expect(sub.parties.sole.role).to eq("client")
        dry = create(:trip, client: nil, kind: :dry_run)
        expect(dry.parties).to be_empty
      end
    end

    it "shows party checks on the trip's fields (End Customer of another client, client not managed)" do
      within_tenant(company) do
        xyz = create(:client, name: "XYZ Coaches", kind: :transport_company)
        trip = build(:trip, client: xyz, subcontracted: true, client_end_customer: f[:fn])
        expect(trip).not_to be_valid
        expect(trip.errors[:client_end_customer]).to eq([ "F&N Foods is not one of this client's End Customers. Pick one from the list" ])

        trip = build(:trip, client: f[:fn])
        expect(trip).not_to be_valid
        expect(trip.errors[:client]).to eq([ "F&N Foods is not in Managed Clients. Add it as a client first, then pick it here" ])
      end
    end

    it "copies the End Customer to a return trip" do
      within_tenant(company) do
        trip = build(:trip, client: f[:abc], subcontracted: true, client_end_customer: f[:fn])
        result = Trips::Save.call(trip:, attributes: {}, return_attributes: { starts_on: trip.starts_on, start_time: "17:00", end_time: "18:00",
                                                                             stops_attributes: [ { position: 0, name: "A", use: "pu" }, { position: 1, name: "B", use: "do" } ] }, user:)
        expect(result.return_trip.reload.client_end_customer_id).to eq(f[:fn].id)
      end
    end
  end

  describe "the trip JSON" do
    it "keeps client_end_customer_id and lists the parties" do
      sign_in_as(user)
      trip = within_tenant(company) { create(:trip, client: f[:abc], subcontracted: true, client_end_customer: f[:fn]) }
      get api_v1_trip_path(trip)
      expect(json.dig(:data, :client_end_customer_id)).to eq(f[:fn].id)
      expect(json.dig(:data, :parties).map { it.slice(:role, :name, :billed) })
        .to eq([ { role: "client", name: "ABC Transport", billed: true }, { role: "end_customer", name: "F&N Foods", billed: false } ])
    end
  end

  describe "Client Invoices" do
    before { travel_to Time.zone.local(2026, 11, 2, 9, 0) }

    it "bills the billed party: the End Customer when its row is billed (Bill To, V7-G1), with its own key per run" do
      within_tenant(company) do
        f[:fn].update!(managed: true)
        trip = create(:trip, client: f[:abc], subcontracted: true, client_end_customer: f[:fn], starts_on: Date.new(2026, 10, 1))
        run_of(trip, 6)
        trip.parties.find_by!(role: "client").update!(billed: false)
        trip.parties.find_by!(role: "end_customer").update!(billed: true)

        entities = ClientInvoices::Billable.call(month: Date.new(2026, 10, 1))
        expect(entities.map { [ it.client.name, it.bill.size, it.amount ] }).to eq([ [ "F&N Foods", 1, 100 ] ])
        expect(ClientInvoices::Billable.call(month: Date.new(2026, 10, 1), client_id: f[:abc].id)).to be_empty

        invoice = ClientInvoices::Draft.call(client: f[:fn], month: Date.new(2026, 10, 1), user:)
        expect(invoice.lines.sole.runs.sole.client_id).to eq(f[:fn].id)
      end
    end

    it "keeps runs invoiced before the payer changed with the old payer (one billed party: never billed again)" do
      within_tenant(company) do
        trip = create(:trip, client: f[:google], title: "Office Run", starts_on: Date.new(2026, 10, 1))
        run_of(trip, 6)
        run_of(trip, 7)
        ClientInvoices::Draft.call(client: f[:google], month: Date.new(2026, 10, 1), user:)
        run_of(trip, 8)

        trip.update!(client: f[:dbs])
        expect(trip.parties.sole.client_id).to eq(f[:dbs].id)
        entities = ClientInvoices::Billable.call(month: Date.new(2026, 10, 1))
        expect(entities.map { [ it.client.name, it.bill.map(&:date) ] }).to eq([ [ "DBS", [ Date.new(2026, 10, 8) ] ] ])
      end
    end

    it "lets a run be on two parties' invoices but never twice for one party (index billed_once)" do
      within_tenant(company) do
        trip = create(:trip, client: f[:google], starts_on: Date.new(2026, 10, 1))
        occ = run_of(trip, 6)
        a = ClientInvoices::Draft.call(client: f[:google], month: Date.new(2026, 10, 1), user:)
        b = ClientInvoice.create!(client: f[:dbs], created_by: user, bill_to_name: "DBS", terms_days: 30, period_from: occ.date, period_to: occ.date)
        line = b.lines.create!(position: 1, source: "trip", trip:, description: "x", quantity: 1, amount: 100)
        expect(line.runs.create!(occurrence_id: occ.id, occurrence_date: occ.date, amount: 100).client_id).to eq(f[:dbs].id)
        again = a.lines.first
        expect { again.runs.create!(occurrence_id: occ.id, occurrence_date: occ.date, amount: 100) }.to raise_error(ActiveRecord::RecordNotUnique)
      end
    end

    it "lists Ad Hoc Trips under the billed party and Invoice Now bills it" do
      sign_in_as(user)
      trip = within_tenant(company) do
        f[:fn].update!(managed: true)
        trip = create(:trip, client: f[:abc], subcontracted: true, client_end_customer: f[:fn], starts_on: Date.new(2026, 10, 20))
        run_of(trip, 20)
        trip.parties.find_by!(role: "client").update!(billed: false)
        trip.parties.find_by!(role: "end_customer").update!(billed: true)
        trip
      end
      get ad_hoc_api_v1_finance_invoices_path
      expect(json[:data].map { [ it.dig(:client, :name), it[:amount] ] }).to eq([ [ "F&N Foods", "100.0" ] ])

      post api_v1_finance_invoices_path, params: { trip_id: trip.id, client_id: f[:abc].id }, as: :json
      expect(json.dig(:error, :message)).to eq("This client is not billed for the trip, so there is nothing to invoice them. Pick one of the clients the trip bills")
      post api_v1_finance_invoices_path, params: { trip_id: trip.id }, as: :json
      expect(response).to have_http_status(:created), json.inspect
      expect(json[:data]).to include(bill_to_name: "F&N Foods", subtotal: "100.0")
    end
  end

  describe "End Customers" do
    it "counts a party row as in use and moves it on Add as Client (merge)" do
      within_tenant(company) do
        trip = create(:trip, client: f[:abc], subcontracted: true, client_end_customer: f[:fn])
        expect(f[:fn].end_customer_in_use?).to be(true)
        same = create(:client, name: "f&n foods")
        expect(EndCustomers::AddAsClient.call(end_customer: f[:fn])).to eq(same)
        expect(trip.reload.client_end_customer_id).to eq(same.id)
      end
    end
  end
end
