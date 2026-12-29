require "rails_helper"

# The CCA bus charged per billing period (user 2026-12-29): the parent's estimate, the fare suggested to the office and Family Bills give
# the same amount, from one calculator; per-ride CCA is never on them. And a school that pays: the parent accepts no fare.
RSpec.describe "School Bus CCA fee per billing period" do
  let(:company) { create(:company) }
  let(:user) { create(:user, company:, permissions: %w[plans]) }
  let(:fares) do
    { payer: "parents", basis: "distance", trip: "both", cycle: "month", months: (1..11).to_a, distribution: "bill", one_way: { type: "custom" }, different_stops: "higher",
      tiers: [ { max_km: 2, fare: 150, one_way_fare: 95, cca_fare: 550 }, { fare: 240, one_way_fare: 155, cca_fare: 880 } ],
      cca: { on: true, per: "period", price: "fixed", fixed: 660, split: "equal", riders: {} } }
  end
  let!(:f) do
    within_tenant(company) do
      school = School.create!(name: "St. Stephen's School", lat: 1.3138, lng: 103.9283)
      year = AcademicYears::Create.call(school:, start_year: 2027, start_month: 1)
      year.terms.first.update!(starts_on: "2027-01-04", ends_on: "2027-05-28")
      year.terms.second.update!(starts_on: "2027-06-28", ends_on: "2027-11-19")
      SchoolSetup.lock!(school:, year:, section: :calendar, user:)
      FareTables::Save.call(year, fares, user:)
      rider = school.riders.create!(rid: "R1", name: "Lim Kai", grade: "P3", postal: "460101", lat: 1.32, lng: 103.9283, source: "manual", address: "Blk 101", cca_days: [ 2, 4 ])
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
  def table(**attrs) = tenant { FareTable.find_by!(academic_year: f[:year]).update!(attrs) }
  def detail(req) = get(api_v1_bus_request_path(req)).then { json[:data] }
  def draft(month) = tenant { SchoolBills::Draft.call(AcademicYear.find(f[:year].id), month - 1) }
  def lines(month, rid = "R1") = draft(month)[:bills].flat_map { it[:lines] }.select { it[:rid] == rid }.map { it.values_at(:description, :amount) }
  def estimate(**) = tenant { ConvoyApp::Parents::Estimate.call(school: f[:school], year: AcademicYear.find(f[:year].id), point: near, am: true, pm: true, cca: true, start_on: Date.new(2027, 1, 18), **) }

  def request!(**attrs)
    tenant { f[:school].bus_requests.create!({ academic_year: f[:year], child_name: "Lim Kai", parent_name: "Lim Wei", source: "app", submitted_at: 1.day.ago }.merge(near, attrs)) }
  end

  it "is the same in the parent's estimate, the office's suggestion and the bills after it" do
    expect(estimate).to include(amount: 210, fare: 150, cca: 60, cca_later: false, cca_per_ride: nil)
    req = request!(kind: "new", child_name: "Lim Mei", cca: true, start_on: "2027-01-18", estimate: 210)
    d = detail(req)
    expect(d[:quote_default]).to include(amount: "210.0", text: include("S$150.00 + CCA bus S$60.00, S$210.00 a month"))
    expect(d[:fare_check]).to include(amount: "210.0", fare: "150.0", cca: "60.0")
    post accept_api_v1_bus_request_path(req), params: { amount: 210, start_on: "2027-01-18" }, as: :json
    expect(json.dig(:data, :quote)).to include(base: "210.0")
    post record_payment_api_v1_bus_request_path(req), params: { method: "PayNow" }, as: :json
    rider = tenant { req.reload.school_rider }
    expect(rider.cca_days).to eq([ 1, 2, 3, 4, 5 ]) # no CCA bus session set up: every weekday
    expect(lines(2, rider.rid)).to eq([ [ "Lim Mei | 0 to 2 km | 2-way", 150 ], [ "Lim Mei | CCA bus", 60 ] ])
    expect(draft(1)[:skipped].grep(/Lim Mei/).size).to eq(1) # January is on the first invoice, CCA bus included
  end

  it "adds a line to the bills of riders with CCA days; the bills issued stay, and no debit note is suggested for them" do
    table(cca_on: false)
    bill = tenant do
      SchoolBills::Run.call(f[:year].reload, 1, user:)
      SchoolBills::Issue.call(f[:year], 1, user:).sole
    end
    table(cca_on: true)
    tenant { SchoolBills::Run.call(AcademicYear.find(f[:year].id), 1, user:) }
    expect(tenant { [ bill.reload.subtotal, bill.lines.count, SchoolBill.drafts.count ] }).to eq([ 150, 1, 0 ])
    expect(tenant { SchoolBills::Differences.call(AcademicYear.find(f[:year].id)) }).to eq([])
    expect(lines(3)).to eq([ [ "Lim Kai | 0 to 2 km | 2-way", 150 ], [ "Lim Kai | CCA bus", 60 ] ])
    tenant { f[:rider].update!(cca_days: []) }
    expect(lines(3).size).to eq(1)
  end

  it "is not there when the CCA bus is charged per ride" do
    table(cca_per: "trip", cca_fixed: 8)
    expect(estimate).to include(amount: 150, cca: nil, cca_per_ride: 8)
    expect(detail(request!(kind: "new", child_name: "Lim Mei", cca: true, start_on: "2027-01-18"))[:quote_default]).to include(amount: "150.0")
    expect(lines(3)).to eq([ [ "Lim Kai | 0 to 2 km | 2-way", 150 ] ])
  end

  it "follows the school's prices: per tier, by CCA days, one-session riders, and a later start" do
    table(cca_price: "tier")
    expect([ estimate[:cca], estimate(point: far)[:cca] ]).to eq([ 50, 80 ])
    table(cca_price: "fixed", cca_am_on: true, cca_am_type: "pct", cca_am_amount: 10)
    expect([ estimate(pm: false)[:cca], estimate(am: false)[:cca] ]).to eq([ 66, 60 ])
    table(cca_am_type: "fixed", cca_am_amount: 330)
    expect(estimate(pm: false)).to include(amount: 125, cca: 30)
    table(cca_split: "days")
    fee = tenant { SchoolFares::Calculator.new(FareTable.find_by!(academic_year: f[:year]), f[:school]).cca_fee(0, %w[am pm]) }
    expect([ fee.sum, fee.uniq.size > 1 ]).to eq([ 660, true ])
    table(cca_split: "equal")
    expect(estimate(cca_from: Date.new(2027, 3, 1))).to include(amount: 150, cca: 60, cca_later: true)
    tenant { f[:rider].update!(cca_days: []) }
    request!(kind: "new", status: "Active", school_rider: f[:rider], cca: true, cca_from: "2027-03-01", start_on: "2027-01-04")
    expect([ 2, 3 ].map { lines(it).size }).to eq([ 1, 2 ])
  end

  it "starts and stops with a change of service, on the rider record from its date" do
    tenant { f[:rider].update!(cca_days: []) }
    svc = request!(kind: "svc", school_rider: f[:rider], effective_on: "2027-03-01", old_am: true, old_pm: true, old_cca: false, cca: true, current_fare: 150, estimate: 210)
    expect(detail(svc)[:fare]).to include(current: "150.0", new: "210.0", difference: "60.0")
    post confirm_change_api_v1_bus_request_path(svc), params: { amount: 210 }, as: :json
    tenant { BusRequests::Agree.call(BusRequest.find(svc.id), yes: true) }
    expect([ 2, 3 ].map { |m| lines(m).sum(&:last) }).to eq([ 150, 210 ])
    travel_to Time.zone.local(2027, 3, 1, 1, 0)
    tenant { BusRequests::RiderSync.call }
    expect(f[:rider].reload.cca_days).to eq([ 1, 2, 3, 4, 5 ])
    expect(lines(4).sum(&:last)).to eq(210)
  end

  describe "with a flat fare agreed instead of Bus Fares" do
    # An offer in force from January; cca_amount as recorded.
    def agree!(amount, cca_amount:, from: "2027-01-04", **attrs)
      req = request!(kind: "svc", status: "Active", school_rider: f[:rider], effective_on: from, start_on: from, old_am: true, old_pm: true, old_cca: false, **attrs)
      tenant { req.offer!(amount:, base: 150, cca_amount:, unit: "month", from_on: from, offered_at: 1.day.ago) }
      req
    end

    def total(month) = lines(month).sum(&:last)

    it "adds the fee when the CCA bus was not part of it, and takes it off again" do
      tenant { f[:rider].update!(cca_days: []) }
      agree!(190, cca_amount: 0)
      expect(total(3)).to eq(190)
      tenant { f[:rider].update!(cca_days: [ 2 ]) }
      expect(lines(3)).to eq([ [ "Lim Kai | 0 to 2 km | 2-way", 190 ], [ "Lim Kai | CCA bus", 60 ] ])
      expect(draft(3)[:skipped]).to eq([])
      table(cca_per: "trip", cca_fixed: 8)
      expect(total(3)).to eq(190) # per ride: never
      table(cca_per: "period", cca_fixed: 660)
      tenant { f[:rider].update!(cca_days: []) }
      expect(total(3)).to eq(190)
    end

    it "keeps an amount that had the CCA bus in it, and says so when the child no longer takes it" do
      agree!(230, cca_amount: 60)
      expect([ lines(3), draft(3)[:skipped] ]).to eq([ [ [ "Lim Kai | 0 to 2 km | 2-way", 230 ] ], [] ])
      tenant { f[:rider].update!(cca_days: []) }
      expect([ total(3), draft(3)[:skipped] ]).to eq([ 230, [ "Lim Kai: the agreed fare S$230.00 still has the CCA bus (S$60.00) in it" ] ])
    end

    it "does not guess for an offer that did not record it: not added, and the office is told" do
      agree!(190, cca_amount: nil)
      expect([ total(3), draft(3)[:skipped] ]).to eq([ 190, [ "Lim Kai: CCA bus S$60.00 not added, check if the agreed fare S$190.00 includes it" ] ])
    end

    it "suggests and bills the same when the parent asks for the CCA bus, from the bill of its date, and when they stop it" do
      tenant { f[:rider].update!(cca_days: []) }
      agree!(190, cca_amount: 0)
      add = request!(kind: "svc", school_rider: f[:rider], effective_on: "2027-03-01", old_am: true, old_pm: true, old_cca: false, cca: true, current_fare: 190, estimate: 250)
      d = detail(add)
      expect(d[:fare]).to include(current: "190.0", new: "250.0", difference: "60.0")
      expect(d[:fare_check]).to include(suggested: "250.0", amount: "210.0", text: start_with("Agreed fare S$190.00 + CCA bus S$60.00, S$250.00 a month. Bus Fares AY 2027"))
      post confirm_change_api_v1_bus_request_path(add), params: { amount: 250 }, as: :json # no reason needed: as suggested
      expect(json[:data][:quote]).to include(amount: "250.0", base: "210.0", cca_amount: "60.0")
      tenant { BusRequests::Agree.call(BusRequest.find(add.id), yes: true) }
      expect([ total(2), total(3), draft(3)[:skipped] ]).to eq([ 190, 250, [] ])

      travel_to Time.zone.local(2027, 3, 1, 1, 0)
      tenant { BusRequests::RiderSync.call }
      sign_in_as(user)
      drop = request!(kind: "svc", school_rider: f[:rider].reload, effective_on: "2027-05-01", old_am: true, old_pm: true, old_cca: true, cca: false, current_fare: 250)
      expect(detail(drop)[:fare]).to include(new: "190.0", difference: "-60.0")
      post confirm_change_api_v1_bus_request_path(drop), params: { amount: 190 }, as: :json
      expect([ total(4), total(5) ]).to eq([ 250, 190 ])
    end

    it "takes the next offer as the whole amount when the child already had the CCA bus" do
      agree!(190, cca_amount: 0)
      adr = request!(kind: "adr", school_rider: f[:rider], effective_on: "2027-03-01", current_fare: 250, **near)
      post confirm_change_api_v1_bus_request_path(adr), params: { amount: 240, stop: "Blk 101", reason: "Agreed by phone" }, as: :json
      expect(json[:data]).to include(status: "Active", quote: hash_including(base: "210.0", cca_amount: "60.0"))
      expect([ total(2), total(3) ]).to eq([ 250, 240 ])
    end

    it "is the same on the bill of a school that pays per student" do
      table(payer: "school")
      agree!(190, cca_amount: 0)
      expect(total(3)).to eq(250)
    end
  end

  it "stays with a child who moves" do
    adr = request!(kind: "adr", school_rider: f[:rider], effective_on: "2027-02-01", current_fare: 210, **far)
    expect(detail(adr)[:fare_check]).to include(amount: "300.0", fare: "240.0", cca: "60.0")
  end

  describe "when the school pays" do
    before { table(payer: "school") }

    it "confirms a higher fare for a move or a change of service without asking the parent; another date is still asked" do
      adr = request!(kind: "adr", school_rider: f[:rider], effective_on: "2027-02-01", current_fare: 210, **far)
      post confirm_change_api_v1_bus_request_path(adr), params: { amount: 300, stop: "Blk 300" }, as: :json
      expect(json[:data]).to include(status: "Active", change: hash_including(waiting_for_parent: false, agree: nil))
      svc = request!(kind: "svc", school_rider: f[:rider], effective_on: "2027-03-01", old_am: true, old_pm: false, current_fare: 95)
      post confirm_change_api_v1_bus_request_path(svc), params: { amount: 210, reason: "x" }, as: :json
      expect(json[:data]).to include(status: "Active")
      later = request!(kind: "adr", school_rider: f[:rider], effective_on: "2027-04-01", current_fare: 210, **far)
      post confirm_change_api_v1_bus_request_path(later), params: { amount: 300, stop: "Blk 300", from: "2027-04-12" }, as: :json
      expect(json[:data]).to include(status_label: "Waiting for Parent")
    end
  end
end
