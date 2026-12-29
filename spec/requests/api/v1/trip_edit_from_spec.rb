require "rails_helper"

# V9-C1: Edit Trip from a date on, or for one day (PATCH /trips/:id { from, one_day, trip }).
RSpec.describe "Edit Trip: Which Days" do
  let(:company) { create(:company) }
  let(:user) { create(:user, :admin, company:) }
  let(:bus) { within_tenant(company) { create(:vehicle, plate: "PC1111A") } }

  # Mon 1 Feb 2027 is the trip's first day; the office edits on Wed 3 Feb at noon.
  before { travel_to Time.zone.local(2027, 1, 31, 12, 0) }

  def make(**attrs)
    within_tenant(company) do
      Trips::Save.call(trip: Trip.new, user:, attributes: {
        kind: "ad_hoc", client: create(:client), title: "Office Bus", starts_on: "2027-02-01", days: [ 1, 2, 3, 4, 5 ], end_mode: "date", ends_on: "2027-03-31",
        start_time: "07:15", end_time: "08:00", price: 2000, price_basis: "month", skip_public_holidays: false,
        stops_attributes: [ { position: 0, name: "Bishan", use: "pu" }, { position: 1, name: "MBC", use: "do" } ],
        vehicle_requirements_attributes: [ { vehicle_type_id: create(:vehicle_type).id, count: 1 } ], vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: bus.id } ]
      }.merge(attrs)).trip
    end.tap do
      travel_to Time.zone.local(2027, 2, 3, 12, 0)
      sign_in_as(user)
    end
  end

  def edit(trip, trip_params, **which) = patch(api_v1_trip_path(trip.id), params: { **which, trip: trip_params }, as: :json)
  def starts(trip, *days) = within_tenant(company) { days.map { TripOccurrence.find_by!(trip_id: trip.id, date: Date.new(2027, 2, it)).start_time_hm } }
  def february(trip) = TripOccurrence.where(trip_id: trip.id, date: Date.new(2027, 2, 1)..Date.new(2027, 2, 28))

  it "saves From Date: runs from the date on change, the trip comes back as it runs from there" do
    trip = make
    edit(trip, { start_time: "07:00" }, from: "2027-02-10")
    expect(json[:data]).to include(id: trip.id, start_time: "07:00", version: { from: "2027-02-10", until: "2027-03-31", one_day: false, changes_on: nil })
    expect(json[:meta]).to include(from: "2027-02-10", until: "2027-03-31", one_day: false, every_date: false)
    expect(starts(trip, 2, 9, 10, 11)).to eq(%w[07:15 07:15 07:00 07:00])
  end

  it "names the first run on or after the date, and how far a change reaches when a later one follows" do
    trip = make
    edit(trip, { notes: "Later" }, from: "2027-02-22")
    edit(trip, { notes: "New gate" }, from: "2027-02-13") # a Saturday
    expect(json[:meta]).to include(from: "2027-02-15", until: "2027-02-21")
    expect(json[:data]).to include(notes: "New gate", version: { from: "2027-02-13", until: "2027-02-21", one_day: false, changes_on: "2027-02-22" })
  end

  it "saves One Day: that date only" do
    trip = make
    edit(trip, { start_time: "07:00" }, from: "2027-02-10", one_day: true)
    expect(json[:meta]).to include(from: "2027-02-10", until: "2027-02-10", one_day: true)
    expect(starts(trip, 9, 10, 11)).to eq(%w[07:15 07:00 07:15])
  end

  it "keeps the bus of the day and cancelled dates, One Day or From Date" do
    trip = make
    other = within_tenant(company) do
      create(:vehicle, plate: "PC2222B").tap do |v|
        [ 10, 11 ].each { |d| Occurrences::Move.call(occurrence: TripOccurrence.find_by!(trip_id: trip.id, date: Date.new(2027, 2, d)), vehicle: v, scope: "one", user:) }
        Occurrences::Edit.new(TripOccurrence.find_by!(trip_id: trip.id, date: Date.new(2027, 2, 12)), user).cancel!
      end
    end
    edit(trip, { start_time: "07:00" }, from: "2027-02-10", one_day: true)
    edit(trip, { start_time: "07:05" }, from: "2027-02-11")
    within_tenant(company) do
      rows = february(trip).where(date: Date.new(2027, 2, 9)..Date.new(2027, 2, 15)).order(:date)
      expect(rows.map { [ it.date.day, it.start_time_hm, it.vehicle_id, it.status ] })
        .to eq([ [ 9, "07:15", bus.id, "scheduled" ], [ 10, "07:00", other.id, "scheduled" ], [ 11, "07:05", other.id, "scheduled" ],
                 [ 12, "07:05", bus.id, "cancelled" ], [ 15, "07:05", bus.id, "scheduled" ] ])
    end
  end

  it "changes every date when only the price or office details change, whatever date is sent" do
    trip = make
    edit(trip, { price: 2200, requestor_name: "Priya" }, from: "2027-02-10", one_day: true)
    expect(json[:meta]).to include(every_date: true, from: nil, one_day: false)
    within_tenant(company) do
      expect(TripRevision.where(trip_id: trip.id).count).to eq(1)
      expect(february(trip).where(date: Date.new(2027, 2, 4)..).distinct.pluck(:price)).to eq([ 110 ]) # 2,200 over 20 days
    end
  end

  it "refuses what the form does not offer, naming the field" do
    trip = make
    { { from: "2027-02-02" } => [ "from", /has passed/ ], { from: "2027-04-02" } => [ "from", /The trip ends on/ ], { from: "10 Feb" } => [ "from", /Enter the date/ ],
      { from: "2027-02-13", one_day: true } => [ "from", /does not run on/ ] }.each do |which, (field, message)|
      edit(trip, { notes: "x" }, **which)
      expect(response).to have_http_status(:unprocessable_content)
      expect(error_fields.sole).to include(field:, message:)
    end
    edit(trip, { days: [ 1, 2 ] }, from: "2027-02-10", one_day: true)
    expect(error_fields.sole).to include(field: "one_day", message: /Pick From Date/)

    [ { ends_on: "2027-03-15" }, { end_mode: "never" }, { end_mode: "count", occurrence_count: 5 } ].each do |other|
      edit(trip, { notes: "x", **other }, from: "2027-02-10", one_day: true)
      expect(error_fields.sole).to include(field: "one_day", message: /end of the series/)
    end
    edit(trip, { notes: "x", starts_on: "2027-02-10" }, from: "2027-02-10", one_day: true)
    expect(error_fields.sole).to include(field: "one_day", message: /start of the series/)
    edit(trip, { notes: "Gate C", starts_on: "2027-02-01", end_mode: "date", ends_on: "2027-03-31", occurrence_count: nil }, from: "2027-02-10", one_day: true) # the dates it has
    expect(json[:meta]).to include(from: "2027-02-10", one_day: true)

    edit(trip, { days: [ 1, 2 ] }, from: "2027-02-10")
    expect(json[:meta]).to include(from: "2027-02-15")
    once = make(days: [], end_mode: "none", ends_on: nil, starts_on: "2027-02-08", price_basis: "trip")
    edit(once, { notes: "x" }, from: "2027-02-08", one_day: true)
    expect(error_fields.sole).to include(field: "one_day", message: /runs once/)
  end

  it "leaves another company's trip alone" do
    trip = make
    sign_in_as(create(:user, :admin, company: create(:company)))
    edit(trip, { notes: "x" }, from: "2027-02-10")
    expect(response).to have_http_status(:not_found)
  end

  describe "a month with a change from a date and a one-day change" do
    def change_twice(trip, **more)
      edit(trip, { start_time: "07:00", **more }, from: "2027-02-10")
      edit(trip, { notes: "Gate B" }, from: "2027-02-17", one_day: true)
      expect(within_tenant(company) { TripRevision.where(trip_id: trip.id).count }).to eq(3)
    end

    it "bills the monthly price once, and pays the commission of the month once" do
      trip = within_tenant(company) do
        partner = create(:client, name: "ABC Coach", kind: :transport_company, operator: create(:operator))
        make(client: partner, subcontracted: true, client_end_customer_id: create(:client, name: "F&N", managed: true, main_contractor: partner).id, bill_to: "end_customer", commission_kind: "amount", commission_value: 300)
      end
      change_twice(trip)
      within_tenant(company) do
        expect(february(trip).sum { Trips::Commission.new(it.trip).amount(it) }).to eq(300)
        travel_to Time.zone.local(2027, 3, 2)
        february(trip).update_all(status: "completed", completed_via: "driver", ended_at: Time.current)
        expect(ClientInvoices::Billable.call(month: Date.new(2027, 2, 1)).sole.amount).to eq(2000)
      end
    end

    it "pays an operator's monthly cost once" do
      trip = make
      within_tenant(company) do
        van = create(:vehicle, plate: "PD9999Z", operator: create(:operator))
        Assignments::Create.call(trip:, effective_from: Date.new(2027, 2, 4), slots: [ [ nil, 1 ] ], user:, assignee: "operator", operator: van.operator, vehicle: van,
                                 pay_amount: 1000, pay_basis: "month")
      end
      paid = -> { within_tenant(company) { february(trip).sum(:operator_cost) } }
      expect { change_twice(trip) }.not_to(change(&paid))
      expect(paid.call).to eq(850) # 17 of its 20 days
    end

    it "bills a shuttle's monthly price table once" do
      trip = make(kind: "corporate_shuttle", route_label: "MBC", start_time: nil, end_time: nil, price: 0, vehicles_count: 1, price_basis: "month", price_by: "all",
                  price_table: [ { row: "all", col: "all", amount: 2000 } ],
                  runs_attributes: [ { direction: 1, position: 0, times: %w[08:00 08:30] }, { direction: 1, position: 1, times: %w[09:00 09:30] } ])
      runs = within_tenant(company) { trip.reload.runs.map(&:line_id) }
      edit(trip, { runs_attributes: [ { id: runs[0], times: %w[08:10 08:40] }, { id: runs[1] } ], price_table: [ { row: "all", col: "all", amount: 2000 } ] }, from: "2027-02-10")
      expect(json[:meta]).to include(from: "2027-02-10", every_date: false)
      expect(within_tenant(company) { february(trip).sum(:price) }).to eq(2000)
    end
  end
end
