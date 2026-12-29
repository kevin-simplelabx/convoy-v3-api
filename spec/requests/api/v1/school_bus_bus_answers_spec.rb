require "rails_helper"

# School Bus › Requests › the bus of each request (V9-R4 / R7): Same Bus, Different Bus, No Bus, Bus Found, Seat Freed from
# RouteFit::MoveCheck, stored per session (bus_request_sessions) so the list makes no road call, worked out again when
# the request or the plan in use changes; and the plan change that puts the child on that bus.
RSpec.describe "School Bus request bus answers" do
  let(:company) { create(:company) }
  let(:user) { create(:user, company:, permissions: %w[plans]) }
  # AM: bus 1 along 1.33 (R1, R2 | R3), bus 2 along 1.36 (R4 | R5). PM: bus 1 only (R1, R3).
  let!(:f) do
    within_tenant(company) do
      school = School.create!(name: "Hill School", lat: 1.33, lng: 103.90)
      year = AcademicYears::Create.call(school:, start_year: 2026, start_month: 1)
      riders = { "R1" => [ "460101", 1.33, 103.95 ], "R2" => [ "460101", 1.33, 103.95 ], "R3" => [ "460130", 1.33, 103.93 ], "R4" => [ "560201", 1.36, 103.95 ], "R5" => [ "560230", 1.36, 103.92 ] }
               .to_h { |rid, (postal, lat, lng)| [ rid, school.riders.create!(rid:, name: "Child #{rid}", grade: "P3", postal:, lat:, lng:, source: "manual", address: "Blk #{postal[3..]}", am: true, pm: %w[R1 R3].include?(rid)) ] }
      am = plan(school, "am", [ [ "07:00", "07:30", 4, [ [ "East A", "07:00", 1.33, 103.95, %w[R1 R2] ], [ "East B", "07:15", 1.33, 103.93, %w[R3] ] ] ],
                                [ "06:55", "07:30", 3, [ [ "North A", "06:55", 1.36, 103.95, %w[R4] ], [ "North B", "07:12", 1.36, 103.92, %w[R5] ] ] ] ])
      pm = plan(school, "pm", [ [ "14:00", "14:30", 4, [ [ "East B", "14:14", 1.33, 103.93, %w[R3] ], [ "East A", "14:28", 1.33, 103.95, %w[R1] ] ] ] ])
      { school:, year:, riders:, am:, pm: }
    end
  end

  before do
    travel_to Time.zone.local(2026, 11, 2, 9, 0)
    sign_in_as(user)
    allow(Roads).to receive(:pairs).and_wrap_original do |_, pairs| # 2.5 min a km everywhere
      pairs.map { |a, b| [ Roads.round(a), Roads.round(b) ] }.uniq.to_h { |a, b| [ [ a, b ], { min: (Roads.straight_km(a, b) * 2.5).round(1), straight_line: false } ] }
    end
  end

  def plan(school, session, routes)
    p = school.plans.create!(name: "#{session.upcase} Plan 1", session:, effective_from: Date.new(2026, 10, 1), params: { "hardCap" => 60 })
    routes.each_with_index do |(from, to, seats, stops), i|
      r = p.routes.create!(number: i + 1, label: "#{session.upcase} #{i + 1}", start_time: from, end_time: to, student_seats: seats)
      stops.each_with_index do |(name, at, lat, lng, rids), n|
        stop = r.stops.create!(position: n, name:, scheduled_time: at, lat:, lng:, riders_count: rids.size)
        rids.each { SchoolRouteRider.create!(school_route: r, stop:, rid: it) }
      end
    end
    p
  end

  def request!(kind, rid = nil, **attrs)
    within_tenant(company) do
      rider = f[:riders][rid]
      f[:school].bus_requests.create!({ kind:, child_name: rider&.name || "New Child", parent_name: "Parent", submitted_at: 1.day.ago, school_rider: rider, source: "app",
                                        academic_year: f[:year], current_fare: 200 }.merge(attrs))
    end
  end

  def answers! = within_tenant(company) { BusRequestAnswersJob.perform_now(f[:school].id) }
  def rows(req) = within_tenant(company) { req.sessions.reload.to_a }
  def bus(n) = within_tenant(company) { f[:am].routes.find_by!(number: n).id }
  def list(kind, **) = get(api_v1_school_bus_requests_path(f[:school]), params: { kind:, academic_year_id: f[:year].id, ** }).then { json[:data] }
  def check(req, kind = req.kind) = list(kind).find { it[:id] == req.id }[:check]
  def move(rid, lat, lng, postal = "999999", **) = request!("adr", rid, address: "Blk 9 New Road", postal:, lat:, lng:, effective_on: "2026-11-16", **)
  def on_plan(session, date = Date.new(2026, 11, 16)) # { route => [[stop, time, riders]] } of the plan in use on the date
    within_tenant(company) do
      p = f[:school].plans.where(session:, in_use: true).find { it.effective_from <= date && (it.effective_to.nil? || it.effective_to >= date) }
      p.routes.to_h { |r| [ r.label, r.stops.map { |s| [ s.name, s.scheduled_time_hm, s.riders.map(&:rid).sort ] } ] }
    end
  end

  it "answers every kind of request, from stored rows and without a road call on the list" do
    same = move("R3", 1.331, 103.94, pm: false)
    other = move("R1", 1.36, 103.935, pm: false)
    none = move("R5", 1.45, 103.70, pm: false)
    fresh = request!("new", address: "Blk 101 East Road, Singapore 460101", postal: "460101", lat: 1.33, lng: 103.95, pm: false, start_on: "2026-11-16")
    adds = request!("svc", "R2", old_am: true, old_pm: false, am: true, pm: true, effective_on: "2026-11-16")
    drops = request!("svc", "R3", old_am: true, old_pm: true, am: true, pm: false, effective_on: "2026-11-16")
    only_cca = request!("svc", "R1", old_am: true, old_pm: true, am: true, pm: true, cca: true, effective_on: "2026-11-16")
    stops = request!("stop", "R1", last_on: "2026-11-20")
    answers!
    expect(Roads).to have_received(:pairs).once

    expect(check(same)).to include(code: "same_bus", label: "Same Bus", tone: "success", summary: "AM 1", checking: false)
    expect(check(other)).to include(code: "other_bus", label: "Different Bus", tone: "warning", summary: "AM 2 instead of AM 1")
    expect(check(none)).to include(code: "no_bus", label: "No Bus", tone: "danger", reason: "long", summary: "AM: no bus can take this")
    expect(check(fresh)).to include(code: "bus_found", label: "Bus Found", covered: true, summary: "AM 1, same stop as a neighbour", free: 1)
    expect(check(adds)).to include(code: "bus_found", summary: "PM 1, same stop as a neighbour")
    expect(check(drops)).to include(code: "seat_freed", label: "Seat Freed", tone: "neutral", summary: "Comes off PM 1")
    expect(check(only_cca)).to include(code: "no_change", label: "No Change", summary: "The bus stays the same", answers: [])
    expect(check(stops)).to include(code: "seat_freed", summary: "Comes off AM 1 | Comes off PM 1")
    expect(check(other)[:answers].sole).to include(session: "AM", operation: "move", answer: "other_bus", route: "AM 2", current_route: "AM 1", stop: "Blk 9 New Road", joins_stop: false)
    expect(Roads).to have_received(:pairs).once # only the job's
    expect(list("adr", check: "no_bus").pluck(:id)).to eq([ none.id ])
    expect(list("new", check: "covered").pluck(:id)).to eq([ fresh.id ])

    get api_v1_bus_request_path(other) # the drawer says the same, live
    expect(json.dig(:data, :check)).to include(code: "other_bus", summary: "AM 2 instead of AM 1")
    expect(json.dig(:data, :route_fit, :AM)).to include(operation: "move", answer: "other_bus", kind: "new", label: "AM 2", travel_times: "road",
                                                        stop: start_with("New stop at the child’s block, after North"))
    get api_v1_bus_request_path(stops)
    expect(json.dig(:data, :route_fit, :AM)).to include(operation: "leave", kind: "off", label: "AM 1", free: 2, impact: [ "One more seat free" ])
  end

  it "queues the answers when a request or a plan changes, and says so while they are out of date" do
    ActiveJob::Base.queue_adapter.enqueued_jobs.clear
    req = move("R3", 1.331, 103.94, pm: false)
    expect(BusRequestAnswersJob).to have_been_enqueued.with(f[:school].id)
    expect(check(req)).to include(code: "checking", label: "Not Checked", checking: true)
    answers!
    before = rows(req).sole
    expect(check(req)[:checking]).to be(false)

    ActiveJob::Base.queue_adapter.enqueued_jobs.clear
    list("adr")
    expect(BusRequestAnswersJob).not_to have_been_enqueued
    within_tenant(company) { f[:am].routes.first.update!(student_seats: 3, start_time: "06:50") } # a hand edit
    expect(check(req)).to include(code: "same_bus", checking: true) # the last answer until the job has run
    expect(BusRequestAnswersJob).to have_been_enqueued.with(f[:school].id).at_least(:once)
    answers!
    expect(before.reload).to have_attributes(answer: "same_bus")
    expect(check(req)[:checking]).to be(false)

    travel 1.minute
    checked = before.reload.checked_at
    answers! # nothing changed: nothing is worked out again
    expect(before.reload.checked_at).to eq(checked)
    within_tenant(company) { req.reload.update!(am: false, pm: true) }
    answers!
    expect(rows(req).map(&:session)).to eq(%w[PM])
    expect { within_tenant(company) { Plans.resync(f[:am]) } }.to have_enqueued_job(BusRequestAnswersJob)
    expect { BusRequestsDailyJob.perform_now }.to have_enqueued_job(BusRequestAnswersJob).with(f[:school].id)
  end

  it "keeps what the office picked, and tries an estimate again after an hour" do
    allow(Roads).to receive(:pairs).and_raise(Faraday::ConnectionFailed, "down")
    req = move("R3", 1.331, 103.94, pm: false)
    answers!
    row = rows(req).sole
    expect(check(req)).to include(travel_times: "estimate", summary: "AM 1 | straight-line estimate")
    within_tenant(company) { row.update!(picked_route_id: bus(2), picked_place: 1) }
    travel 61.minutes
    allow(Roads).to receive(:pairs).and_wrap_original { |_, pairs| pairs.to_h { |a, b| [ [ Roads.round(a), Roads.round(b) ], { min: 4.0, straight_line: false } ] } }
    answers!
    expect(row.reload).to have_attributes(straight_line_legs: 0, picked_route_id: bus(2), picked_place: 1)
  end

  it "says no plan for a session without one in use on the date, and no location without a pin" do
    late = within_tenant(company) { f[:pm].update!(effective_to: "2026-11-10") && move("R3", 1.331, 103.94) }
    lost = move("R4", nil, nil, pm: false)
    answers!
    expect(check(late)).to include(code: "no_plan", label: "No Plan Yet", summary: "AM 1 | PM: no route plan on this date")
    expect(check(lost)).to include(code: "no_location", label: "Not Checked", summary: "AM: address not on the map")
  end

  it "counts a seat accepted a moment before, also after the plan was split" do
    within_tenant(company) { f[:am].routes.second.update!(hidden: true) } # one free seat, on AM 1
    one, two = [ "One", "Two" ].map { |n| request!("new", child_name: n, address: "Blk 101", postal: "460101", lat: 1.33, lng: 103.95, pm: false, start_on: "2026-11-23") }
    [ one, two ].each { post accept_api_v1_bus_request_path(it), params: { amount: 200, start_on: "2026-11-23", note: "No Bus Fares yet" }, as: :json }
    expect(within_tenant(company) { [ one, two ].map { |r| r.reload.places.map(&:route_label) } }).to eq([ [ "AM 1" ], [] ])

    within_tenant(company) { Plans::ApplyChange.call(f[:school], { session: "AM", from: Date.new(2026, 11, 16), rid: "R5", op: "leave" }) }
    three = request!("new", child_name: "Three", address: "Blk 101", postal: "460101", lat: 1.33, lng: 103.95, pm: false, start_on: "2026-11-23")
    answers!
    expect(check(three)).to include(code: "no_bus", reason: "full")
    post record_payment_api_v1_bus_request_path(one), params: { method: "Cash" }, as: :json # its own held seat does not count against it
    expect(json.dig(:data, :planned)).to include(ok: true, lines: [ "AM from 23/11/2026: joins AM 1, East A. No one else changes" ])
  end

  describe "the route plan change" do
    def apply(**change) = within_tenant(company) { Plans::ApplyChange.call(f[:school], { session: "AM", from: Date.new(2026, 11, 16), **change }) }
    def home(lat, lng, postal = "") = { ll: [ lat, lng ], postal: }

    it "puts the child where the answer says: the same bus, place and times" do
      req = move("R1", 1.36, 103.935, pm: false)
      answers!
      row = rows(req).sole
      expect(row).to have_attributes(answer: "other_bus", route_label: "AM 2", place: 1)
      post confirm_change_api_v1_bus_request_path(req), params: { amount: 180, stop: "Blk 9 New Road" }, as: :json
      expect(json.dig(:data, :planned, :lines).sole).to start_with("AM from 16/11/2026: moves to AM 2, Blk 9 New Road. ")
      after = on_plan("am")
      expect(after["AM 1"]).to eq([ [ "East A", "07:00", %w[R2] ], [ "East B", "07:15", %w[R3] ] ])
      expect(after["AM 2"].map { it.values_at(0, 2) }).to eq([ [ "North A", %w[R4] ], [ "Blk 9 New Road", %w[R1] ], [ "North B", %w[R5] ] ])
      expect(after["AM 2"].second.second).to eq(row.stop_time_hm)
      expect(on_plan("pm")).to eq("PM 1" => [ [ "East B", "14:14", %w[R3] ], [ "East A", "14:28", %w[R1] ] ]) # only the morning moves
      expect(on_plan("am", Date.new(2026, 11, 15))["AM 1"].first.last).to eq(%w[R1 R2])
    end

    it "takes the picked bus and place while it can, on the plan after the split and the later ones" do
      later = within_tenant(company) do
        f[:am].update!(effective_to: "2026-11-30")
        plan(f[:school], "am", [ [ "07:00", "07:30", 4, [ [ "East A", "07:00", 1.33, 103.95, %w[R1 R2 R3] ] ] ], [ "06:55", "07:30", 3, [ [ "North A", "06:55", 1.36, 103.95, %w[R4 R5] ] ] ] ])
          .tap { it.update!(effective_from: "2026-12-01") }
      end
      out = apply(op: "join", rid: "N1", home: home(1.36, 103.935), stop_name: "Picked", route_id: bus(1), place: 0)
      expect(out[:txt]).to eq("AM from 16/11/2026: joins AM 1, Picked")
      expect(on_plan("am")["AM 1"].map(&:first)).to eq([ "Picked", "East A", "East B" ])
      expect(on_plan("am", later.effective_from)["AM 1"].map(&:first)).to include("Picked")
      within_tenant(company) do
        r = SchoolRoute.find_by!(school_plan_id: out[:plans].find { it.effective_from == Date.new(2026, 11, 16) }.id, number: 1)
        expect(r).to have_attributes(riders_count: 4, start_time_hm: r.stops.first.scheduled_time_hm)
        expect(r.stops.map(&:position)).to eq([ 0, 1, 2 ])
      end
    end

    it "goes to the best bus when the picked one is full" do
      within_tenant(company) { f[:am].routes.first.update!(student_seats: 3) }
      expect(apply(op: "join", rid: "N1", home: home(1.331, 103.94), stop_name: "X", route_id: bus(1))[:txt]).to include("joins AM 2, X")
    end

    it "keeps the rider counts when the child joins a stop of the route they are on" do
      out = apply(op: "move", rid: "R3", home: home(1.33, 103.95, "460101"))
      expect(out).to include(ok: true, txt: "AM from 16/11/2026: moves to AM 1, East A")
      expect(on_plan("am")["AM 1"]).to eq([ [ "East A", on_plan("am")["AM 1"].first.second, %w[R1 R2 R3] ] ])
      within_tenant(company) { expect(SchoolRouteStop.where(name: "East A").order(:id).last.riders_count).to eq(3) }
    end

    it "changes nothing when no bus can take the child" do
      out = apply(op: "move", rid: "R3", home: home(1.45, 103.70))
      expect(out).to eq(ok: false, txt: "The new address does not fit a running AM route, so the old pick-up stays until replanned")
      expect(within_tenant(company) { f[:school].plans.where(session: "am").count }).to eq(1)
    end

    it "uses the drop-off point for the afternoon of a new child" do
      req = request!("new", "R2", address: "Blk 9 Far Away", postal: "460101", lat: 1.33, lng: 103.95, dropoff_postal: "460130", dropoff_lat: 1.33, dropoff_lng: 103.93,
                                  dropoff_address: "Blk 130", am: false, start_on: "2026-11-16", status: "Active")
      within_tenant(company) { BusRequests::PlanSync.call(req) }
      expect(on_plan("pm")["PM 1"].first).to eq([ "East B", "14:14", %w[R2 R3] ])
    end
  end
end
