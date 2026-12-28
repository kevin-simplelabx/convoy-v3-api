require "rails_helper"

# V7-G1: Bill To + Commission. Bill To flips which party row is billed (the End Customer must be a Managed Client);
# commission (amount | percent) only while the End Customer is billed, GST included, percent of the price before GST,
# an amount per trip or spread like a day / month price; lines in Operator Payments (source commission) for the Managed
# Operator linked to the transport-company client, ready once the run is done, none for cancelled runs / handover halves.
RSpec.describe "Bill To and commission" do
  let(:company) { create(:company) }
  let!(:f) do
    within_tenant(company) do
      FinanceSetting.current.update!(gst_on: true, gst_rate: 9, gst_mode: "excl")
      abc_op = create(:operator, name: "ABC Transport Pte Ltd", paynow_uen: "201912345K", payment_method: "paynow")
      abc = create(:client, name: "ABC Transport", kind: :transport_company, operator: abc_op)
      fn = create(:client, name: "F&N Foods", managed: true, main_contractor: abc)
      nyp = create(:client, name: "Nanyang Polytechnic", managed: false, main_contractor: abc)
      { abc:, abc_op:, fn:, nyp: }
    end
  end
  let(:user) { create(:user, company:, name: "Marcus Lim", permissions: %w[finance vehicles]) }

  def run_of(trip, day, month: 10, **attrs)
    date = Date.new(2026, month, day)
    TripOccurrence.create!({ trip:, client: trip.client, date:, start_time: 480, end_time: 540, starts_at: date.in_time_zone.change(hour: 8),
                             ends_at: date.in_time_zone.change(hour: 9), kind: "ad_hoc", trip_label: "T-#{day}", price: 200, run_key: "k#{month}#{day}" }.merge(attrs))
  end

  def billed_trip(**attrs)
    create(:trip, { client: f[:abc], subcontracted: true, client_end_customer: f[:fn], bill_to: "end_customer", title: "F&N Plant Visit",
                    starts_on: Date.new(2026, 10, 1), commission_kind: "percent", commission_value: 10 }.merge(attrs))
  end

  describe "Bill To on the trip" do
    before { sign_in_as(user) }

    it "bills the End Customer from the trip form, and switching back to the client clears the commission" do
      post api_v1_trips_path, params: { trip: { kind: "ad_hoc", client_id: f[:abc].id, subcontracted: true, client_end_customer_id: f[:fn].id,
                                                bill_to: "end_customer", commission_kind: "amount", commission_value: 15, title: "Plant Visit",
                                                starts_on: "2026-12-01", start_time: "08:00", end_time: "09:00", price: 200,
                                                stops_attributes: [ { position: 0, name: "A", use: "pu" }, { position: 1, name: "B", use: "do" } ],
                                                vehicle_requirements_attributes: [ { vehicle_type_id: create(:vehicle_type).id, count: 1 } ] } }, as: :json
      expect(response).to have_http_status(:created)
      expect(json[:data]).to include(bill_to: "end_customer", commission_kind: "amount", commission_value: "15.0")
      expect(json.dig(:data, :parties).map { it.slice(:role, :billed) }).to eq([ { role: "client", billed: false }, { role: "end_customer", billed: true } ])

      trip_id = json.dig(:data, :id)
      patch api_v1_trip_path(trip_id), params: { trip: { bill_to: "client" } }, as: :json
      expect(json[:data]).to include(bill_to: "client", commission_kind: nil, commission_value: nil)
      expect(json.dig(:data, :parties).map { it.slice(:role, :billed) }).to eq([ { role: "client", billed: true }, { role: "end_customer", billed: false } ])
    end

    it "refuses an End Customer that is not a Managed Client, a School Run, no End Customer, and a percent over 100" do
      within_tenant(company) do
        trip = build(:trip, client: f[:abc], subcontracted: true, client_end_customer: f[:nyp], bill_to: "end_customer")
        expect(trip).not_to be_valid
        expect(trip.errors[:client_end_customer]).to eq([ "Nanyang Polytechnic is not in Managed Clients, so it cannot be invoiced. Add it as a client first" ])

        trip = build(:trip, client: f[:abc], subcontracted: true, bill_to: "end_customer")
        expect(trip).not_to be_valid
        expect(trip.errors[:bill_to]).to eq([ "Pick the End Customer first, or bill the client" ])

        trip = build(:trip, client: f[:abc], kind: :school_run, direction: "to_school", subcontracted: true, client_end_customer: f[:fn], bill_to: "end_customer")
        expect(trip).not_to be_valid
        expect(trip.errors[:bill_to]).to eq([ "A School Run cannot be billed to an End Customer. Bill the client" ])

        trip = build(:trip, client: f[:abc], subcontracted: true, client_end_customer: f[:fn], bill_to: "end_customer", commission_kind: "percent", commission_value: 120)
        expect(trip).not_to be_valid
        expect(trip.errors[:commission_value]).to eq([ "Commission cannot be over 100%" ])
      end
    end

    it "keeps the End Customer of a transport-company client when we are the main contractor; removing it bills the client" do
      within_tenant(company) do
        trip = billed_trip
        trip.update!(subcontracted: false)
        expect(trip.reload).to have_attributes(subcontracted: false, client_end_customer_id: f[:fn].id, bill_to: "end_customer")

        trip.update!(client_end_customer_id: nil)
        expect(trip.reload).to have_attributes(bill_to: "client", commission_kind: nil)
        expect(trip.parties.sole).to have_attributes(role: "client", billed: true)
      end
    end

    it "copies Bill To and the commission to a return trip" do
      within_tenant(company) do
        trip = build(:trip, client: f[:abc], subcontracted: true, client_end_customer: f[:fn], bill_to: "end_customer", commission_kind: "percent", commission_value: 5)
        ret = Trips::Save.call(trip:, attributes: {}, user:, return_attributes: { starts_on: trip.starts_on, start_time: "17:00", end_time: "18:00",
                                                                                 stops_attributes: [ { position: 0, name: "B", use: "pu" }, { position: 1, name: "A", use: "do" } ] }).return_trip
        expect(ret.reload).to have_attributes(bill_to: "end_customer", commission_kind: "percent", commission_value: 5)
      end
    end

    it "invoices the End Customer (Client Invoices bill the billed party)" do
      travel_to Time.zone.local(2026, 11, 2, 9, 0)
      within_tenant(company) do
        run_of(billed_trip, 6)
        expect(ClientInvoices::Billable.call(month: Date.new(2026, 10, 1)).map { [ it.client.name, it.amount ] }).to eq([ [ "F&N Foods", 200 ] ])
      end
    end
  end

  describe "commission amounts" do
    it "takes a percent of the price before GST, pays an amount per run, spreads a monthly amount like the price" do
      within_tenant(company) do
        excl = Cancellations::Gst.new(on: true, rate: 9.to_d, mode: "excl")
        incl = Cancellations::Gst.new(on: true, rate: 9.to_d, mode: "incl")
        trip = billed_trip
        occ = run_of(trip, 6, price: 218)
        expect(Trips::Commission.new(trip, gst: excl).amount(occ)).to eq(21.8)
        expect(Trips::Commission.new(trip, gst: incl).amount(occ)).to eq(20) # 218 incl. GST = 200 before GST

        trip.update!(commission_kind: "amount", commission_value: 15)
        expect(Trips::Commission.new(trip, gst: incl).amount(occ)).to eq(15)

        monthly = billed_trip(days: [ 1, 2, 3, 4, 5 ], end_mode: "never", price_basis: "month", price: 1000, commission_kind: "amount", commission_value: 100)
        expect(Trips::Commission.new(monthly, gst: excl).amount(run_of(monthly, 7, price: 50))).to eq(5) # 50 / 1000 of the month price

        two = billed_trip(vehicles_count: 2, price_per: "route", price_basis: "day", days: [ 1, 2, 3, 4, 5 ], end_mode: "never", price: 400,
                          commission_kind: "amount", commission_value: 40)
        two.vehicle_requirements.first.update!(count: 2)
        expect(Trips::Commission.new(two, gst: excl).amount(run_of(two, 8, price: 200, slot_no: 2))).to eq(20) # each bus half the day

        trip.update!(bill_to: "client")
        expect(Trips::Commission.new(trip.reload, gst: excl).amount(occ)).to eq(0)
      end
    end
  end

  describe "Operator Payments" do
    before do
      travel_to Time.zone.local(2026, 11, 2, 9, 0)
      within_tenant(company) { FinanceApprover.create!(user:, can_approve: true) }
      sign_in_as(user)
    end

    let!(:runs) do
      within_tenant(company) do
        trip = billed_trip
        [ run_of(trip, 6), run_of(trip, 7, status: "cancelled", cancelled_at: Time.current), run_of(trip, 8, part: 2, price: 0),
          run_of(trip, 20, month: 11) ]
      end
    end

    it "lists one commission line per run that ran for the client's Managed Operator, and approves it into a batch" do
      get api_v1_finance_operator_pay_requests_path
      group = json[:data].sole
      expect(group).to include(operator: { id: f[:abc_op].id, name: "ABC Transport Pte Ltd" }, client_id: nil, to_approve: "20.0", not_ready: 1)
      expect(group[:items].map { it.slice(:ref, :source, :amount, :ready, :why) }).to eq([
        { ref: "commission:#{runs[0].id}:2026-10-06", source: "commission", amount: "20.0", ready: true, why: nil },
        { ref: "commission:#{runs[3].id}:2026-11-20", source: "commission", amount: "20.0", ready: false, why: "Not run yet" }
      ])
      expect(group.dig(:items, 0)).to include(description: "Commission | F&N Plant Visit", details: "T-6 | 8:00\u00a0AM | Billed to F&N Foods | 10% of S$200.00 | GST included")

      post api_v1_finance_operator_pay_approve_path, params: { refs: [ group.dig(:items, 0, :ref) ], pay_date: "2026-11-10" }, as: :json
      expect(response).to have_http_status(:created)
      expect(json.dig(:data, :operators, 0, :lines, 0)).to include(source: "commission", amount: "20.0")
      get api_v1_finance_operator_pay_requests_path
      expect(json[:data].sole[:items].pluck(:ref)).to eq([ "commission:#{runs[3].id}:2026-11-20" ])
    end

    it "holds the lines under the client while no Managed Operator is linked" do
      within_tenant(company) { f[:abc].update!(operator: nil) }
      get api_v1_finance_operator_pay_requests_path
      group = json[:data].sole
      expect(group).to include(operator: { id: nil, name: "ABC Transport" }, client_id: f[:abc].id, to_approve: "0.0",
                               pays_by: { method: "Not set", to: "Add payment details in Managed Operators", warn: true })
      expect(group.dig(:items, 0, :why)).to eq("Link ABC Transport to its Managed Operator (Managed Clients > Edit) to pay the commission")
    end
  end

  describe "linking the Managed Operator to a client" do
    before { sign_in_as(user) }

    it "sets it on a transport company only" do
      patch api_v1_client_path(f[:abc]), params: { client: { operator_id: nil } }, as: :json
      expect(json[:data]).to include(operator_id: nil, operator: nil)
      patch api_v1_client_path(f[:abc]), params: { client: { operator_id: f[:abc_op].id } }, as: :json
      expect(json[:data]).to include(operator: { id: f[:abc_op].id, name: "ABC Transport Pte Ltd" })

      patch api_v1_client_path(f[:fn]), params: { client: { operator_id: f[:abc_op].id } }, as: :json
      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig(:error, :message)).to include("Only a transport company client has an operator")
    end
  end
end
