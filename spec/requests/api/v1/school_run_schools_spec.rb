require "rails_helper"

# V7-G2: School Run with several schools. Schools are trip_parties rows (role school) with their own calendar; stops and
# students point at their school; the run happens on any day one school is open (no per-school time shift); Who Do You
# Bill? shares the Client Price (amount / percent, last payer takes the rounding cent); Client Invoices bill each payer
# its share once per run, a closed school pays nothing per trip (per month only with Charge for No School Days off).
RSpec.describe "School Run with several schools" do
  include ActiveJob::TestHelper

  let(:company) { create(:company) }
  let!(:f) do
    within_tenant(company) do
      FinanceSetting.current.update!(gst_on: false)
      cal_a = create(:calendar, kind: :school, name: "School A Calendar")
      cal_b = create(:calendar, kind: :school, name: "School B Calendar")
      cal_a.days.create!(kind: :hol, starts_on: "2026-11-04", label: "A Sports Day") # Wed: only A closed
      cal_b.days.create!(kind: :hol, starts_on: "2026-11-05", label: "B Founders Day") # Thu: only B closed
      cal_a.days.create!(kind: :hol, starts_on: "2026-11-06", label: "Term Break") # Fri: both closed
      cal_b.days.create!(kind: :hol, starts_on: "2026-11-06", label: "Term Break")
      cal_a.days.create!(kind: :early, starts_on: "2026-11-03", usual_time: "13:30", new_time: "12:00") # Tue: A early
      abc = create(:client, name: "ABC Transport", kind: :transport_company)
      { cal_a:, cal_b:, a: create(:client, name: "School A"), b: create(:client, name: "School B"), c: create(:client, name: "School C"),
        abc:, ea: create(:client, name: "East School", main_contractor: abc), eb: create(:client, name: "West School", managed: false, main_contractor: abc),
        type: create(:vehicle_type, seats: 13) }
    end
  end
  let(:user) { create(:user, company:, permissions: %w[finance vehicles]) }

  before { travel_to Time.zone.local(2026, 11, 2, 6, 0) }

  def school_run(**attrs)
    { kind: "school_run", session: "pm", starts_on: "2026-11-02", days: [ 1, 2, 3, 4, 5 ], end_mode: "date", ends_on: "2027-03-31", price: 200, price_basis: "trip",
      schools: [ { client_id: f[:a].id, calendar_id: f[:cal_a].id }, { client_id: f[:b].id, calendar_id: f[:cal_b].id } ],
      payer_split_by: "amount", payers: [ { client_id: f[:a].id, share_value: 120 }, { client_id: f[:b].id, share_value: 80 } ],
      vehicle_requirements_attributes: [ { vehicle_type_id: f[:type].id, count: 1 } ],
      stops_attributes: [
        { position: 0, name: "School A", use: "pu", scheduled_time: "13:40", school_client_id: f[:a].id,
          students_attributes: [ { name: "Lim Jia Hui", school_client_id: f[:a].id } ] },
        { position: 1, name: "School B", use: "pu", scheduled_time: "13:55", school_client_id: f[:b].id,
          students_attributes: [ { name: "Ali Hassan", school_client_id: f[:b].id } ] },
        { position: 2, name: "Tampines Hub", use: "do", scheduled_time: "14:30" }
      ] }.merge(attrs)
  end

  def save(**attrs)
    Trips::Save.call(trip: Trip.new, attributes: school_run(**attrs), user:).trip
  end

  def update(trip, **attrs)
    Trips::Save.call(trip: Trip.find(trip.id), attributes: attrs, user:).trip
  end

  def rows(trip, from = Date.new(2026, 11, 2), to = Date.new(2026, 11, 6))
    trip = Trip.includes(*Occurrences::Sync::TRIP_INCLUDES).find(trip.id)
    Occurrences::Generator.new(context: Calendars::Context.for(company, from:, to:), fleet: Occurrences::Fleet.new).rows(trip, from, to)
  end

  describe "saving the schools" do
    it "keeps a row per school with its calendar, the first school as the client, stops / students linked, and the split" do
      sign_in_as(user)
      post api_v1_trips_path, params: { trip: school_run }, as: :json
      expect(response).to have_http_status(:created), json.inspect
      d = json[:data]
      expect(d).to include(client_id: f[:a].id, calendar_id: nil, payer_split_by: "amount")
      expect(d[:schools]).to eq([ { client_id: f[:a].id, name: "School A", calendar_id: f[:cal_a].id, charge_no_school_days: true },
                                  { client_id: f[:b].id, name: "School B", calendar_id: f[:cal_b].id, charge_no_school_days: true } ])
      expect(d[:payers].map { [ it[:client_id], it[:share_value] ] }).to eq([ [ f[:a].id, "120.0" ], [ f[:b].id, "80.0" ] ])
      expect(d[:stops].map { it[:school_client_id] }).to eq([ f[:a].id, f[:b].id, nil ])
      expect(d[:stops].first(2).map { it.dig(:students, 0, :school_client_id) }).to eq([ f[:a].id, f[:b].id ])

      # Remove School B: its stop / student lose the school, the trip takes School A's calendar, one payer at full price.
      patch api_v1_trip_path(d[:id]), params: { trip: { schools: [ { client_id: f[:a].id, calendar_id: f[:cal_a].id } ],
                                                        payers: [ { client_id: f[:a].id } ], lock_version: d[:lock_version] } }, as: :json
      expect(response).to have_http_status(:ok), json.inspect
      expect(json[:data]).to include(calendar_id: f[:cal_a].id, payer_split_by: nil)
      expect(json.dig(:data, :parties).map { it.slice(:role, :client_id, :billed, :share_value, :calendar_id) })
        .to eq([ { role: "school", client_id: f[:a].id, billed: true, share_value: nil, calendar_id: nil } ])
      expect(json.dig(:data, :stops, 1, :school_client_id)).to be_nil
      expect(json.dig(:data, :stops, 1, :students, 0, :school_client_id)).to be_nil
    end

    it "keeps each school's row id when the list is reordered (stops keep their school)" do
      within_tenant(company) do
        trip = save
        ids = trip.parties.reload.to_h { [ it.client_id, it.id ] }
        trip = update(trip, schools: [ { client_id: f[:b].id, calendar_id: f[:cal_b].id }, { client_id: f[:a].id, calendar_id: f[:cal_a].id } ])
        expect(trip.reload.client_id).to eq(f[:b].id)
        expect(trip.parties.map { [ it.id, it.position ] }).to eq([ [ ids[f[:b].id], 0 ], [ ids[f[:a].id], 1 ] ])
        expect(trip.stops.first.school_client_id).to eq(f[:a].id)
      end
    end

    it "refuses a split that does not add up, a missing Client Price, a repeated school and a payer not on the trip" do
      within_tenant(company) do
        expect { save(payers: [ { client_id: f[:a].id, share_value: 120 }, { client_id: f[:b].id, share_value: 70 } ]) }
          .to raise_error(ActiveRecord::RecordInvalid, /must add up to S\$200.00, with an amount for each/)
        expect { save(payers: [ { client_id: f[:a].id, share_value: 200 }, { client_id: f[:b].id } ]) }
          .to raise_error(ActiveRecord::RecordInvalid, /with an amount for each/)
        expect { save(price: 0) }.to raise_error(ActiveRecord::RecordInvalid, /Enter the Client Price before sharing it between 2 bills/)
        expect { save(schools: [ { client_id: f[:a].id }, { client_id: f[:a].id } ]) }.to raise_error(ActiveRecord::RecordInvalid, /The same school is on the list twice/)
        expect { save(payers: [ { client_id: f[:c].id } ]) }.to raise_error(ActiveRecord::RecordInvalid, /can only be the main contractor or a school/)
        trip = save(payer_split_by: "percent", payers: [ { client_id: f[:a].id, share_value: 60 }, { client_id: f[:b].id, share_value: 40 } ])
        expect(trip.reload.split_by_percent?).to be(true)
      end
    end

    it "under a main contractor: schools are its End Customers, a billed one must be a Managed Client, the contractor can be billed too" do
      within_tenant(company) do
        base = school_run(client_id: f[:abc].id, subcontracted: true).except(:payers, :payer_split_by)
        expect { Trips::Save.call(trip: Trip.new, user:, attributes: base) }.to raise_error(ActiveRecord::RecordInvalid, /School A is not one of this main contractor's schools/)

        attrs = base.merge(schools: [ { client_id: f[:ea].id, calendar_id: f[:cal_a].id }, { client_id: f[:eb].id, calendar_id: f[:cal_b].id } ],
                           stops_attributes: base[:stops_attributes].map { it.except(:school_client_id).merge(students_attributes: []) })
        trip = Trips::Save.call(trip: Trip.new, user:, attributes: attrs).trip
        expect(trip.parties.reload.map { [ it.role, it.client_id, it.billed ] })
          .to eq([ [ "client", f[:abc].id, true ], [ "school", f[:ea].id, false ], [ "school", f[:eb].id, false ] ])
        expect(trip.client_end_customer_id).to eq(f[:ea].id)

        bill_west = { payer_split_by: "amount", payers: [ { client_id: f[:abc].id, share_value: 150 }, { client_id: f[:eb].id, share_value: 50 } ] }
        expect { Trips::Save.call(trip: Trip.find(trip.id), user:, attributes: bill_west) }
          .to raise_error(ActiveRecord::RecordInvalid, /West School is not in Managed Clients, so it cannot be invoiced/)
        f[:eb].update!(managed: true)
        Trips::Save.call(trip: Trip.find(trip.id), user:, attributes: bill_west)
        expect(trip.parties.reload.select(&:billed?).map { [ it.client_id, it.share_value ] }).to eq([ [ f[:abc].id, 150 ], [ f[:eb].id, 50 ] ])
      end
    end

    it "counts the trip under each school's calendar (Settings > Calendars) and refuses to delete it" do
      within_tenant(company) do
        save
        expect(f[:cal_b].in_use?).to be(true)
        expect(Calendars::TripsUsing.call(calendar: f[:cal_b], year: 2026).sole[:skipped].map { it[:reason] }).to include("Term Break")
      end
    end
  end

  describe "runs" do
    it "runs on every day one school is open, skips the day both are closed, and does not move for one school's early day" do
      within_tenant(company) do
        trip = save
        r = rows(trip)
        expect(r.map { [ it.date.day, it.skip_reason, it.start_time ] })
          .to eq([ [ 2, nil, 820 ], [ 3, nil, 820 ], [ 4, nil, 820 ], [ 5, nil, 820 ], [ 6, "Term Break", 820 ] ])
      end
    end

    it "leaves a School Run with one school exactly as before (same rows and digests; its calendar still moves times)" do
      within_tenant(company) do
        trip = save(schools: [ { client_id: f[:a].id } ], payers: [], payer_split_by: nil, calendar_id: f[:cal_a].id,
                    stops_attributes: school_run[:stops_attributes].map { it.except(:school_client_id) })
        before = rows(trip)
        expect(before.map { [ it.date.day, it.skip_reason, it.start_time ] })
          .to eq([ [ 2, nil, 820 ], [ 3, nil, 730 ], [ 4, "A Sports Day", 820 ], [ 5, nil, 820 ], [ 6, "Term Break", 820 ] ])
        ctx = Calendars::Context.for(company, from: Date.new(2026, 11, 2), to: Date.new(2026, 11, 6))
        expect(before.reject(&:skip_reason).map(&:date))
          .to eq((Date.new(2026, 11, 2)..Date.new(2026, 11, 6)).select { ctx.runs_on?(days: trip.days, skip_public_holidays: true, calendar_id: f[:cal_a].id, date: it) })

        # Add a second school, then take it away again: the rows and their digests are what they were.
        update(trip, schools: school_run[:schools])
        expect(rows(trip).map(&:digest)).not_to eq(before.map(&:digest))
        update(trip, schools: [ { client_id: f[:a].id, calendar_id: f[:cal_a].id } ], payers: [ { client_id: f[:a].id } ])
        expect(rows(trip).map(&:to_h)).to eq(before.map(&:to_h))
        expect(rows(trip).map(&:digest)).to eq(before.map(&:digest))
        expect(Occurrences::Verify.call).to be_empty
      end
    end
  end

  describe "Who Do You Bill? split (parties.js split)" do
    def parts(trip, price, day)
      ctx = Calendars::Context.for(company, from: Date.new(2026, 11, 1), to: Date.new(2026, 11, 30))
      Trips::PayerSplit.new(Trip.includes(:parties).find(trip.id), ctx).call(price, Date.new(2026, 11, day)).map { it.amount.to_s("F") }
    end

    it "pays each its own share; per trip a closed school pays 0; per month it keeps paying unless No School days are not charged" do
      within_tenant(company) do
        trip = save
        expect(parts(trip, 200, 2)).to eq(%w[120.0 80.0])
        expect(parts(trip, 200, 4)).to eq(%w[0.0 80.0]) # A closed
        month = update(trip, price_basis: "month")
        expect(parts(month, 100, 4)).to eq(%w[60.0 40.0])
        update(trip, price_basis: "month",
                                 schools: [ { client_id: f[:a].id, calendar_id: f[:cal_a].id, charge_no_school_days: false }, { client_id: f[:b].id, calendar_id: f[:cal_b].id } ])
        expect(parts(trip, 100, 4)).to eq(%w[0.0 40.0])
      end
    end

    it "gives the last payer the rounding cent (three schools)" do
      within_tenant(company) do
        trip = save(schools: [ { client_id: f[:a].id }, { client_id: f[:b].id }, { client_id: f[:c].id } ], payer_split_by: "percent",
                    payers: [ { client_id: f[:a].id, share_value: 33.33 }, { client_id: f[:b].id, share_value: 33.33 }, { client_id: f[:c].id, share_value: 33.34 } ],
                    stops_attributes: school_run[:stops_attributes].map { it.except(:school_client_id).merge(students_attributes: []) })
        expect(parts(trip, 100, 2)).to eq(%w[33.33 33.33 33.34])
        expect(parts(trip, 10, 2)).to eq(%w[3.33 3.33 3.34])
      end
    end
  end

  describe "Client Invoices" do
    before do
      travel_to Time.zone.local(2026, 11, 9, 9, 0)
      within_tenant(company) do
        @trip = save
        Occurrences::Sync.call(trips: [ @trip ])
      end
    end

    let(:month) { Date.new(2026, 11, 1) }

    it "bills each school its share on its own invoice, skips a closed school's day, and bills a run once per party" do
      within_tenant(company) do
        e = ClientInvoices::Billable.call(month:).to_h { [ it.client.name, it.bill.map { |r| [ r.date.day, r.price.to_s("F") ] } ] }
        expect(e["School A"]).to eq([ [ 2, "120.0" ], [ 3, "120.0" ], [ 5, "120.0" ], [ 9, "120.0" ] ])
        expect(e["School B"]).to eq([ [ 2, "80.0" ], [ 3, "80.0" ], [ 4, "80.0" ], [ 9, "80.0" ] ])

        a = ClientInvoices::Draft.call(client: f[:a], month:, user:)
        expect(a.subtotal).to eq(480)
        expect(a.lines.sole.runs.map(&:split_share).uniq).to eq([ true ])
        left = ClientInvoices::Billable.call(month:)
        expect(left.map(&:client)).to eq([ f[:b] ])
        expect(ClientInvoices::Draft.call(client: f[:b], month:, user:).subtotal).to eq(320)
        expect(ClientInvoices::Billable.call(month:)).to be_empty
      end
    end

    it "keeps runs billed whole before the split with that party, and charges each payer its own cancellation fee on its share" do
      within_tenant(company) do
        trip = Trip.find(@trip.id)
        update(trip, payers: [ { client_id: f[:a].id } ])
        Occurrences::Sync.call(trips: [ trip ])
        ClientInvoices::Draft.call(client: f[:a], month:, user:) # every run so far billed whole to School A
        update(trip, payers: school_run[:payers], payer_split_by: "amount") # split again
        Occurrences::Sync.call(trips: [ trip ])
        expect(ClientInvoices::Billable.call(month:)).to be_empty

        # Cancelled by the client 100 min before the 13:40 start: Full by the default policy, each payer on its own share.
        occ = TripOccurrence.find_by!(trip_id: trip.id, date: Date.new(2026, 11, 10))
        occ.update_columns(status: "cancelled", cancelled_by_client: true, cancelled_at: Time.zone.local(2026, 11, 10, 12, 0)) # rubocop:disable Rails/SkipsModelValidations
        travel_to Time.zone.local(2026, 11, 10, 18, 0)
        fees = ClientInvoices::Billable.call(month:).to_h { [ it.client.name, it.fees.map { |x| [ x.occ.id, x.amount.to_s("F"), x.split ] } ] }
        expect(fees).to eq("School A" => [ [ occ.id, "120.0", true ] ], "School B" => [ [ occ.id, "80.0", true ] ])
        invoice = ClientInvoices::Draft.call(client: f[:b], month:, user:)
        expect(invoice.lines.sole.runs.sole.slice(:occurrence_id, :client_id, :split_share)).to eq("occurrence_id" => occ.id, "client_id" => f[:b].id, "split_share" => true)
      end
    end
  end
end
