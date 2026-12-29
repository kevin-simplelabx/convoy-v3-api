require "rails_helper"

# School Bus requests: different morning and afternoon stops (V9-E4) from the quote to Family Bills, and the fares of a
# request kept as a log (V9-R8): every offer with the parent's answer, and when the parent is asked again.
RSpec.describe "School Bus fares of a request" do
  let(:company) { create(:company) }
  let(:user) { create(:user, company:, permissions: %w[plans]) }
  let!(:f) do
    within_tenant(company) do
      school = School.create!(name: "St. Stephen's School", lat: 1.3138, lng: 103.9283)
      year = AcademicYears::Create.call(school:, start_year: 2027, start_month: 1)
      year.terms.first.update!(starts_on: "2027-01-04", ends_on: "2027-05-28")
      year.terms.second.update!(starts_on: "2027-06-28", ends_on: "2027-11-19")
      SchoolSetup.lock!(school:, year:, section: :calendar, user:)
      FareTables::Save.call(year, { payer: "parents", basis: "distance", trip: "both", cycle: "month", months: (1..11).to_a, distribution: "bill",
                                    one_way: { type: "custom" }, different_stops: "half_each",
                                    tiers: [ { max_km: 2, fare: 150, one_way_fare: 95 }, { fare: 240, one_way_fare: 155 } ] }, user:)
      rider = school.riders.create!(rid: "R1", name: "Lim Kai", grade: "P3", postal: "460101", lat: 1.32, lng: 103.9283, source: "manual", address: "Blk 101")
      %w[am pm].each do |session|
        plan = school.plans.create!(name: "#{session.upcase} Plan", session:, effective_from: Date.new(2026, 10, 1), in_use: true)
        route = plan.routes.create!(number: 1, label: "#{session.upcase} 1", start_time: "07:00", end_time: "07:30", student_seats: 10)
        stop = route.stops.create!(position: 0, name: "Blk 101", scheduled_time: "07:00", lat: 1.32, lng: 103.9283)
        SchoolRouteRider.create!(school_route: route, stop:, rid: "R1")
      end
      family = school.families.create!(code: "F001", name: "Lim Family")
      FamilyRider.create!(family:, school:, rid: "R1")
      { school:, year:, rider:, family: }
    end
  end
  let(:near) { { address: "Blk 101", postal: "460101", lat: 1.32, lng: 103.9283 } }
  let(:far) { { address: "Blk 300", postal: "520300", lat: 1.36, lng: 103.9283 } }

  before do
    travel_to Time.zone.local(2027, 1, 11, 9, 0)
    sign_in_as(user)
  end

  def tenant(&) = within_tenant(company, &)
  def detail(req) = get(api_v1_bus_request_path(req)).then { json[:data] }
  def with_prefix(place, prefix) = place.transform_keys { :"#{prefix}_#{it}" }

  def request!(**attrs)
    tenant do
      f[:school].bus_requests.create!({ academic_year: f[:year], child_name: "Lim Kai", parent_name: "Lim Wei", school_rider: f[:rider], source: "app",
                                        submitted_at: 1.day.ago }.merge(near, attrs))
    end
  end

  # The morning stays at Blk 101, the afternoon moves to Blk 300.
  def move!(**attrs)
    request!(kind: "adr", am: false, pm: true, effective_on: "2027-02-01", current_fare: 150, old_address: "Blk 101", old_postal: "460101",
             **far, **with_prefix(near, "stay"), **attrs)
  end

  # Kai's line on the Family Bills of a month (1 = Jan).
  def bill_line(month) = tenant { SchoolBills::Draft.call(f[:year], month - 1)[:bills].flat_map { it[:lines] }.find { it[:rid] == "R1" } }

  describe "different morning and afternoon stops" do
    it "quotes a new request with another drop-off by the school's rule, and bills the agreed fare even when the rule changes later" do
      req = request!(kind: "new", start_on: "2027-01-18", **with_prefix(far, "dropoff"))
      d = detail(req)
      expect(d[:quote_default]).to include(amount: "195.0", unit: "month")
      expect(d[:quote_default][:text]).to include("0 to 2 km and Above 2 km, Half of each fare: S$75.00 + S$120.00, S$195.00 a month")
      expect(d[:fare_check]).to include(amount: "195.0", different_stops: "half_each", parts: %w[75.0 120.0], rule_text: "Half of each fare: S$75.00 + S$120.00")
      expect(d[:fare_check][:places].map { it.slice(:session, :address, :km, :tier, :fares) })
        .to eq([ { session: "AM", address: "Blk 101", km: 0.8, tier: 1, fares: { two: "150.0", one: "95.0" } },
                 { session: "PM", address: "Blk 300", km: 5.2, tier: 2, fares: { two: "240.0", one: "155.0" } } ])

      post accept_api_v1_bus_request_path(req), params: { amount: 195, start_on: "2027-01-18" }, as: :json
      expect(json[:data][:quote]).to include(amount: "195.0", base: "195.0", different_stops: "half_each", from_on: "2027-01-18", accepted_at: nil)
      expect(bill_line(2)).to include(amount: 150) # not agreed yet: the home of the rider record
      post record_payment_api_v1_bus_request_path(req), params: { method: "PayNow" }, as: :json
      expect(json[:data][:quote]).to include(accepted_amount: "195.0", accepted_at: be_present)
      expect(bill_line(2)).to include(amount: 195, description: "Lim Kai | 0 to 2 km and Above 2 km | 2-way")

      tenant { f[:year].fare_table.update!(different_stops: "two_one_way") }
      expect(bill_line(2)[:amount]).to eq(195)
      expect(detail(request!(kind: "new", start_on: "2027-01-18", child_name: "Lim Mei", **with_prefix(far, "dropoff")))[:quote_default]).to include(amount: "250.0")
    end

    it "keeps the bills of a fare agreed before the rule existed" do
      req = request!(kind: "new", start_on: "2027-01-04", status: "Active", **with_prefix(far, "dropoff"))
      tenant { req.offer!(amount: 150, base: 150, unit: "month", offered_at: 1.day.ago, accepted_amount: 150, accepted_at: 1.day.ago) }
      expect(bill_line(2)[:amount]).to eq(150)
    end

    it "charges a move of the afternoon only for both places, from the bill after the move, until the address is edited" do
      req = move!
      expect(detail(req)[:fare_check]).to include(amount: "195.0", rule_text: "Half of each fare: S$75.00 + S$120.00")
      post confirm_change_api_v1_bus_request_path(req), params: { amount: 195, stop: "Blk 300" }, as: :json
      expect(json[:data]).to include(status_label: "Waiting for Parent", quote: hash_including(base: "195.0", different_stops: "half_each"))
      tenant { BusRequests::Agree.call(req.reload, yes: true) }
      expect([ bill_line(1)[:amount], bill_line(2)[:amount] ]).to eq([ 150, 195 ])

      travel_to Time.zone.local(2027, 2, 1, 1, 0)
      tenant { BusRequests::RiderSync.call }
      expect(f[:rider].reload).to have_attributes(address: "Blk 101", postal: "460101") # the morning's place
      expect(detail(req)[:events].first[:text]).to eq("Rider record keeps Blk 101: only the afternoon moves, from 01/02/2027")
      expect(bill_line(3)[:amount]).to eq(195)
      tenant { f[:rider].reload.update!(address: "Blk 9", postal: "460009", lat: 1.321, lng: 103.9283) }
      expect(bill_line(3)[:amount]).to eq(150)
    end
  end

  describe "a fare the company agreed instead of Bus Fares (V9-E2)" do
    def active!(amount:, base:, from:, kind: "adr", **attrs)
      req = request!(kind:, status: "Active", effective_on: from, start_on: from, current_fare: 150, **attrs)
      tenant { req.offer!(amount:, base:, unit: "month", from_on: from, offered_at: 1.day.ago) }
    end

    it "is what a new child pays on Family Bills until the next offer, Extra Charges on top" do
      req = request!(kind: "new", start_on: "2027-01-18")
      post accept_api_v1_bus_request_path(req), params: { amount: 460, start_on: "2027-01-18", reason: "Longer route" }, as: :json
      expect(json[:data][:quote]).to include(amount: "460.0", base: "150.0", reason: "Longer route", note: nil)
      expect(bill_line(2)[:amount]).to eq(150) # an offer is not a fare yet
      post record_payment_api_v1_bus_request_path(req), params: { method: "PayNow" }, as: :json
      expect((2..11).map { bill_line(it)[:amount] }.uniq).to eq([ 460 ])
      expect(tenant { SchoolBills::Draft.call(f[:year], 0)[:skipped] }).to include(start_with("Lim Kai: this month is on the first invoice"))
      tenant { f[:school].fare_adjustments.create!(academic_year: f[:year], kind: "pct", value: 10, name: "Fuel", from_month: "2027-04-01", to_month: "2027-04-01") }
      expect([ bill_line(3)[:amount], bill_line(4)[:amount] ]).to eq([ 460, 506 ])

      svc = request!(kind: "svc", effective_on: "2027-06-01", old_am: true, old_pm: true, pm: false, current_fare: 460)
      post confirm_change_api_v1_bus_request_path(svc), params: { amount: 95 }, as: :json # Bus Fares again
      expect(json[:data][:status]).to eq("Active")
      expect([ bill_line(5)[:amount], bill_line(6)[:amount] ]).to eq([ 460, 95 ]) # morning only
    end

    it "is billed after a change of address and a change of service, from their dates" do
      active!(amount: 300, base: 240, from: "2027-03-01", **far)
      active!(amount: 280, base: 240, from: "2027-05-01", kind: "svc", old_am: true, old_pm: false)
      expect([ 2, 3, 4, 5 ].map { bill_line(it)[:amount] }).to eq([ 150, 300, 300, 280 ])
      expect(tenant { SchoolFares::RiderPlaces.of(f[:rider], on: Date.new(2027, 5, 1))[:agreed].amount }).to eq(280)
    end

    it "is left when the amount is what Bus Fares said, when the parent said no, or when the school now bills another way" do
      active!(amount: 240, base: 240, from: "2027-03-01")
      request!(kind: "adr", status: "Not Agreed", effective_on: "2027-04-01").then { |r| tenant { r.offer!(amount: 500, base: 240, unit: "month", offered_at: 1.day.ago, declined_at: Time.current) } }
      expect(bill_line(4)[:amount]).to eq(150)
      agreed = SchoolFares::RiderPlaces::Agreed.new(amount: 460.to_d, month: true)
      expect(tenant { [ agreed.fits?(FareTable.new(cycle: "month")), agreed.fits?(FareTable.new(cycle: "period")), agreed.fits?(nil) ] }).to eq([ true, false, true ])
    end

    it "needs the reason when the office changes the fare of a move" do
      post confirm_change_api_v1_bus_request_path(move!), params: { amount: 120, stop: "Blk 300" }, as: :json
      expect(json.dig(:error, :fields).sole).to eq(field: "reason", code: "required", message: "Enter the reason for the different fare. The parent sees it")
    end
  end

  it "uses the next bill for a start between two terms: the quote, the first invoice, and no second bill for it" do
    tenant { f[:year].fare_table.update!(cycle: "period") && f[:year].fare_table.reload }
    allow(FareTables::Calc).to receive(:call).and_wrap_original do |call, *args| # Semester 1 S$600, Semester 2 S$900
      call.call(*args).map { |row| row.merge(std: row[:std].transform_values { |v| v.merge(periods: [ 600.to_d, 900.to_d ]) }) }
    end
    req = request!(kind: "new", start_on: "2027-06-10", child_name: "Lim Mei", school_rider: nil)
    expect(detail(req)[:quote_default]).to include(amount: "900.0", unit: "semester")
    post accept_api_v1_bus_request_path(req), params: { amount: 900, start_on: "2027-06-10" }, as: :json
    expect(json[:data][:first_bill]).to include(period: "Semester 2", subtotal: "900.0")
    post record_payment_api_v1_bus_request_path(req), params: { method: "Cash" }, as: :json
    draft = tenant { SchoolBills::Draft.call(f[:year], 1) }
    expect(draft[:skipped]).to include(start_with("Lim Mei: this month is on the first invoice"))
    expect(draft[:bills].flat_map { it[:lines] }.pluck(:child_name)).not_to include("Lim Mei")
  end

  it "says the unit the school bills in: the offer, the history and the Convoy App" do
    tenant { f[:year].fare_table.update!(cycle: "period") }
    req = move!
    post confirm_change_api_v1_bus_request_path(req), params: { amount: 700, stop: "Blk 300", reason: "Longer route" }, as: :json
    expect(json[:data][:quote]).to include(unit: "semester")
    expect(json[:data][:events].first[:text]).to eq("New pick-up Blk 300, S$700.00 a semester from 01/02/2027. Waiting for the parent to agree. Fare changed: Longer route")
    expect(tenant { ConvoyApp::Parents::Present.line(req.reload, "Accepted", "SimpleDrive") }).to include("The fare goes from S$150.00 to S$700.00 a semester")
    open = request!(kind: "svc", effective_on: "2027-02-01", old_am: true, old_pm: false, estimate: 600)
    expect(detail(open)[:fare]).to include(current: nil, new: "150.0", difference: nil, unit: "semester") # Bus Fares, not the old estimate
  end

  describe "asking the parent" do
    def ask(req, amount, from: nil) = tenant { BusRequests::AskParent.call(BusRequest.find(req.id), amount:, from_on: from && Date.parse(from)) }

    def accepted!(req, amount, from: "2027-02-01")
      tenant { req.fare_offers.create!(company:, source: "app", amount:, unit: "month", from_on: from, offered_at: 1.day.ago, accepted_amount: amount, accepted_at: 1.day.ago) }
    end

    it "asks only above the fare paid now and the last accepted one, or when a move starts on another date" do
      req = move!
      expect([ ask(req, 150), ask(req, 150.01), ask(req, 120, from: "2027-02-08") ]).to eq([ nil, "fare", "date" ])
      accepted!(req, 195)
      expect([ ask(req, 195), ask(req, 180), ask(req, 196), ask(req, 195, from: "2027-02-08"), ask(req, 200, from: "2027-02-08") ]).to eq([ nil, nil, "fare", "date", "fare" ])

      svc = request!(kind: "svc", effective_on: "2027-02-01", old_am: true, old_pm: false, current_fare: 95)
      expect([ ask(svc, 95, from: "2027-02-08"), ask(svc, 150) ]).to eq([ nil, "fare" ])
    end

    it "applies a fare the parent accepted with the request straight away" do
      req = move!
      accepted!(req, 195)
      post confirm_change_api_v1_bus_request_path(req), params: { amount: 195, stop: "Blk 300" }, as: :json
      expect(json[:data]).to include(status: "Active", change: hash_including(agree: nil, waiting_for_parent: false))
      expect(json[:data][:fare_offers].pluck(:source, :amount, :accepted_amount)).to eq([ [ "app", "195.0", "195.0" ], [ "office", "195.0", nil ] ])
    end

    it "keeps every offer: a refused one, a moved date the parent agrees to, and the reason they read" do
      req = move!
      post confirm_change_api_v1_bus_request_path(req), params: { amount: 260, stop: "Blk 300", reason: "Longer route" }, as: :json
      expect(json[:data]).to include(status: "Accepted", quote: hash_including(amount: "260.0", reason: "Longer route", by: user.name))
      tenant { BusRequests::Agree.call(req.reload, yes: false) }
      expect(detail(req)[:change]).to include(agree: "no", waiting_for_parent: false)

      post confirm_change_api_v1_bus_request_path(req), params: { amount: 150, stop: "Blk 300", from: "2027-01-04" }, as: :json
      expect(json.dig(:error, :fields).sole).to include(field: "from", message: "Pick a start date from today")
      post confirm_change_api_v1_bus_request_path(req), params: { amount: 150, stop: "Blk 300", from: "2027-02-08", reason: "Same fare as now" }, as: :json
      expect(json[:data]).to include(status_label: "Waiting for Parent", change: hash_including(effective_on: "2027-02-01", agree: "wait"))
      tenant do
        req.reload
        expect(ConvoyApp::Parents::Present.badge(req)[:label]).to eq("Agree to New Date")
        expect(ConvoyApp::Parents::Present.line(req, "Accepted", "SimpleDrive"))
          .to eq("SimpleDrive confirmed the change. It can start on 8 Feb 2027, you asked for 1 Feb 2027 (Same fare as now). Agree to apply it.")
        BusRequests::Agree.call(req, yes: true)
      end
      d = detail(req)
      expect(d[:change]).to include(effective_on: "2027-02-08", agree: "yes")
      expect(d[:fare_offers].map { [ it[:amount], it[:declined_at].present?, it[:accepted_amount] ] }).to eq([ [ "260.0", true, nil ], [ "150.0", false, "150.0" ] ])
      expect(d[:events].pluck(:text)).to include("Parent agreed to the new date")
    end
  end
end
