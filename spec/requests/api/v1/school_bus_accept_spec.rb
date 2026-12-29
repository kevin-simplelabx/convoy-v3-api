require "rails_helper"

# School Bus › Bus Service Requests › Accept: the bus found on the running AM routes (same block, a new stop, no bus
# once the seat is held), the Bus Fares quote, the first invoice, the child on the rider list and in a family, Lapsed
# after the confirm hours, Re-offer, Record First Invoice Paid, bulk accept and the auto-accept banner.
RSpec.describe "School Bus request accept" do
  let(:company) { create(:company) }
  let(:user) { create(:user, company:, permissions: %w[plans]) }
  let!(:f) do
    within_tenant(company) do
      school = School.create!(name: "St. Stephen's School", lat: 1.3138, lng: 103.9283)
      year = AcademicYears::Create.call(school:, start_year: 2027, start_month: 1)
      year.terms.first.update!(starts_on: "2027-01-04", ends_on: "2027-05-28")
      year.terms.second.update!(starts_on: "2027-06-28", ends_on: "2027-11-19")
      SchoolSetup.lock!(school:, year:, section: :calendar, user:)
      FareTables::Save.call(year, { payer: "parents", basis: "distance", trip: "both", cycle: "period", distribution: "equal",
                                    one_way: { type: "pct", value: 60 }, tiers: [ { max_km: 3, fare: 1680 }, { max_km: 6, fare: 1920 }, { fare: 2400 } ],
                                    small: { on: false }, express: { on: false }, cca: { on: false } }, user:)
      rider = school.riders.create!(rid: "R1", name: "Lim Kai", grade: "P3", postal: "460101", lat: 1.33, lng: 103.93, source: "manual",
                                    parent_contact: "+65 9000 1111")
      plan = school.plans.create!(name: "AM Plan 1", session: "am", effective_from: Date.new(2026, 10, 1))
      route = plan.routes.create!(number: 1, label: "AM 1", start_time: "07:00", end_time: "07:30", student_seats: 2)
      stop = route.stops.create!(position: 0, name: "Blk 101 Bedok North", scheduled_time: "07:00", lat: 1.33, lng: 103.93)
      SchoolRouteRider.create!(school_route: route, stop:, rid: rider.rid)
      mk = lambda do |child, postal, lat, lng, phone|
        school.bus_requests.create!(academic_year: year, child_name: child, parent_name: "Ng Mei Ling", parent_phone: phone, postal:, lat:, lng:,
                                    pm: false, start_on: "2027-01-04", submitted_at: 2.days.ago, level: "P1", source: "console")
      end
      { school:, year:, route:, same: mk.("Ng Jun Jie", "460101", 1.3301, 103.9301, "+65 8123 4410"),
        near: mk.("Ng Xin Yi", "460216", 1.335, 103.935, "8123-4410"), sib: mk.("Tan Ryan", "460300", 1.36, 103.96, "+65 9000 1111") }
    end
  end

  before do
    travel_to Time.zone.local(2026, 11, 2, 9, 0)
    sign_in_as(user)
  end

  def detail(req) = get(api_v1_bus_request_path(req)).then { json[:data] }

  it "quotes from Bus Fares, accepts with a first invoice, lapses, re-offers and records the payment" do
    d = detail(f[:same])
    expect(d[:check]).to include(code: "bus_found", label: "Bus Found", covered: true, free: 1, summary: "AM 1, same stop as a neighbour", checking: false)
    expect(d[:route_fit][:AM]).to include(operation: "join", answer: "bus_found", kind: "fits", label: "AM 1", stop: "Blk 101 Bedok North", tm: "07:00")
    expect(d[:quote_default]).to include(amount: "504.0", unit: "semester", start_on: "2027-01-04")
    expect(d[:quote_default][:text]).to include("Route Fit: AM 1, same stop as a neighbour", "Bus Fares AY 2027: 1.9 km from school, 0 to 3 km, one way")
    expect(detail(f[:near])[:check]).to include(code: "bus_found", label: "Bus Found", covered: false)

    post accept_api_v1_bus_request_path(f[:same]), params: { amount: 900, start_on: "2027-01-04" }, as: :json
    expect(json.dig(:error, :message)).to eq("Add a note for the parent: the fare differs from Bus Fares")
    post accept_api_v1_bus_request_path(f[:same]), params: { amount: 504, start_on: "2027-01-04" }, as: :json
    d = json[:data]
    expect(d).to include(status: "Accepted", offer_by: "2026-11-04T09:00:00.000+08:00", hours_left: 48)
    expect(d[:quote]).to include(amount: "504.0", base: "504.0", unit: "semester", by: user.name)
    expect(d[:first_bill]).to include(number: "INV-2026-000001", period: "Semester 1", total: "504.0", status: "open")
    expect(d[:places]).to eq([ { session: "AM", operation: "join", route_id: f[:route].id, route: "AM 1", kind: "fits", stop: "Blk 101 Bedok North", place: nil, delta_minutes: "0.0" } ])
    expect(d[:rider]).to include(rid: "M-0001")
    expect(d[:family]).to include(code: "FAM-0001", name: "NG Family")
    family = d[:family][:id]
    bill = within_tenant(company) { SchoolBill.find(d[:first_bill][:id]) } # the first invoice names the family and has its one line
    expect(bill).to have_attributes(bill_to_code: "FAM-0001", family_id: family)
    expect(within_tenant(company) { bill.lines.map { it.slice(:rid, :child_name, :description, :amount) } })
      .to eq([ { "rid" => "M-0001", "child_name" => "Ng Jun Jie", "description" => "Ng Jun Jie | First month, Semester 1", "amount" => 504 } ])
    get api_v1_family_path(family)
    expect(json.dig(:data, :riders).sole).to include(unpaid: { request_id: f[:same].id, bill_number: "INV-2026-000001", overdue: false }, leave: nil)
    expect(d[:events].first[:text]).to eq("Ng Jun Jie added to the rider list as M-0001 (Unpaid) and linked to NG Family (FAM-0001)")
    expect(d[:events].second[:text]).to eq("Accepted at S$504.00 a semester. First invoice INV-2026-000001 sent. Parent has 48 hours to pay")

    # The held seat fills AM 1, so the other child no longer fits
    expect(detail(f[:near])[:check]).to include(code: "no_bus", label: "No Bus", reason: "full", summary: "AM: no bus can take this | straight-line estimate")
    expect(json.dig(:data, :route_fit, :AM)).to include(kind: "full", routes: [ "AM 1" ])

    travel_to Time.zone.local(2026, 11, 4, 10, 0)
    sign_in_as(user)
    expect(detail(f[:same])).to include(status: "Lapsed", can: hash_including(reoffer: true, record_payment: true, accept: false))
    get api_v1_family_path(family) # Lapsed: overdue, and "Remove from Rider List" in the family too
    expect(json.dig(:data, :riders).sole).to include(unpaid: hash_including(overdue: true),
                                                     leave: hash_including(request_id: f[:same].id, button: "Remove from Rider List", label: "Offer lapsed"))
    post reoffer_api_v1_bus_request_path(f[:same])
    expect(json[:data]).to include(status: "Accepted", offer_by: "2026-11-06T10:00:00.000+08:00")
    expect(json.dig(:data, :first_bill, :number)).to eq("INV-2026-000001")
    post record_payment_api_v1_bus_request_path(f[:same]), as: :json
    expect(json.dig(:error, :message)).to eq("Pick how it was paid")
    post record_payment_api_v1_bus_request_path(f[:same]), params: { method: "Barter" }, as: :json
    expect(response).to have_http_status(:unprocessable_content)
    post record_payment_api_v1_bus_request_path(f[:same]), params: { method: "PayNow" }, as: :json
    expect(json.dig(:meta, :methods)).to include("PayNow", "Bank Transfer", "Cash")
    expect(json[:data]).to include(status: "Active")
    expect(json.dig(:data, :first_bill)).to include(status: "paid", method: "PayNow")
    expect(json[:data][:events].second[:text]).to eq("First invoice paid by PayNow. Service is active")
    expect(json.dig(:data, :planned, :lines)).to eq([ "AM from 04/01/2027: joins AM 1, Blk 101 Bedok North. No one else changes" ])

    # Bulk: the sibling of the first child (same phone) joins the same family
    post accept_api_v1_school_bus_requests_path(f[:school]), params: { ids: [ f[:near].id ] }, as: :json
    expect(json[:data]).to eq(updated: 1, no_bus: [ { id: f[:near].id, child_name: "Ng Xin Yi", sessions: [ "AM" ] } ]) # AM 1 is full
    expect(detail(f[:near])).to include(status: "Accepted", family: hash_including(code: "FAM-0001"))
    expect(within_tenant(company) { SchoolBill.pluck(:number).sort }).to eq(%w[INV-2026-000001 INV-2026-000002])
  end

  it "writes a renewing child's first invoice to the family they are already in, with a start date from the year when none was asked" do
    renewal = within_tenant(company) do
      fam = f[:school].families.create!(code: "FAM-0040", name: "LIM Family", name_mode: "custom")
      FamilyRider.create!(family: fam, school: f[:school], rid: "R1")
      f[:school].bus_requests.create!(academic_year: f[:year], child_name: "Lim Kai", parent_name: "Lim Boon", postal: "460101", lat: 1.33, lng: 103.93, pm: false,
                                      start_on: nil, submitted_at: 2.days.ago, level: "P4", source: "app", renew: true, school_rider: f[:school].riders.find_by!(rid: "R1"))
    end
    expect(detail(renewal)[:quote_default]).to include(start_on: "2027-01-04")
    post accept_api_v1_bus_request_path(renewal), params: { amount: 504, start_on: "2027-01-04" }, as: :json
    expect(json[:data]).to include(status: "Accepted", family: hash_including(code: "FAM-0040"))
    bill = within_tenant(company) { SchoolBill.find(json.dig(:data, :first_bill, :id)) }
    expect(bill.bill_to_code).to eq("FAM-0040")
    expect(within_tenant(company) { bill.lines.sole }).to have_attributes(rid: "R1", child_name: "Lim Kai")
  end

  it "says which session has no route plan" do
    both, pm_only = within_tenant(company) do
      mk = lambda do |child, am, pm|
        f[:school].bus_requests.create!(academic_year: f[:year], child_name: child, parent_name: "Ng", postal: "460101", lat: 1.3301, lng: 103.9301, am:, pm:,
                                        start_on: "2027-01-04", submitted_at: 2.days.ago, level: "P1", source: "console")
      end
      [ mk.("Both Ways", true, true), mk.("Afternoon Only", false, true) ]
    end
    expect(detail(both)[:check]).to include(code: "no_plan", label: "No Plan Yet", covered: true, summary: "AM 1, same stop as a neighbour | PM: no route plan on this date")
    expect(detail(pm_only)[:check]).to include(code: "no_plan", covered: false)
  end

  it "leaves the suggested amount empty when there is no estimate and no distance to price" do
    no_estimate = within_tenant(company) do
      f[:school].bus_requests.create!(academic_year: f[:year], child_name: "No Estimate", parent_name: "Ng", postal: "460101", am: true, pm: true,
                                      start_on: "2027-01-04", submitted_at: 2.days.ago, level: "P1", source: "console")
    end
    expect(detail(no_estimate)[:quote_default]).to include(amount: nil, start_on: "2027-01-04")
    expect(detail(no_estimate)[:quote_default][:text]).to include("The address is not on the map, so enter the fare")
  end

  it "lists requests the scheduled registration would auto-accept" do
    within_tenant(company) do
      SchoolRegistrations.build(f[:year]).tap { it.assign_attributes(status: "scheduled", auto_siblings: true, siblings_need_cover: false) }.save!
    end
    within_tenant(company) { BusRequestAnswersJob.perform_now(f[:school].id) }
    get api_v1_school_bus_requests_path(f[:school]), params: { academic_year_id: f[:year].id }
    expect(json.dig(:meta, :auto_accept)).to eq(count: 1, ids: [ f[:sib].id ])
    expect(json.dig(:meta, :service_check)).to eq(none: false, plan: "AM Plan 1 (current)")
    expect(json[:data].first).to include(lat: be_present, lng: be_present, located: true, can: hash_including(accept: true, decline: true, record_payment: false))
    expect(json[:data].to_h { [ it[:child_name], it.dig(:check, :label) ] }).to eq("Ng Jun Jie" => "Bus Found", "Ng Xin Yi" => "Bus Found", "Tan Ryan" => "Bus Found")
    get api_v1_school_bus_requests_path(f[:school]), params: { academic_year_id: f[:year].id, check: "covered" }
    expect(json[:data].size).to eq(1)
  end
end
