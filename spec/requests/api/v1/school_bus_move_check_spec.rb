require "rails_helper"

# GET /bus_requests/:id/move_check (V9-E1, Review on Map): every bus of one session on a date, with its stops and times.
RSpec.describe "School Bus request move check" do
  include_context "with bus request plans"

  def check(req, session: "AM", **) = get(move_check_api_v1_bus_request_path(req), params: { session:, ** }).then { json[:data] }
  def error(req, **) = check(req, **).then { json[:error].merge(status: response.status) }
  def tags(bus) = bus[:rows].map { it.values_at(:name, :tag) }

  describe "a change of address" do
    it "keeps the own bus when it fits best, and answers every bus with its stops" do
      data = check(move("R3", 1.331, 103.94, pm: false))
      expect(response).to have_http_status(:ok)
      expect(data).to include(date: "2026-11-16", changes_on: "2026-11-16", session: "AM", operation: "move", answer: "same_bus", reason: nil, no_plan: false,
                              best: bus(1), straight_line_legs: 0, plan: { id: f[:am].id, name: "AM Plan 1" }, plan_digest: be_present,
                              home: { lat: 1.331, lng: 103.94, postal: "999999" },
                              current: { route_id: bus(1), route_label: "AM 1", stop_id: Integer, stop_name: "East B", time: "07:15", alone: true })
      own, other = data[:list]
      expect(own).to include(route_id: bus(1), route_label: "AM 1", own: true, ok: true, why: [], seats_left: 1, joins_stop: false, stop_name: nil, place: 1, places: 1, end: "07:30", end_was: "07:30", start_was: "07:00")
      expect(own.keys).to match_array(%i[route_id route_label own ok why seats_left joins_stop stop_name place places time start start_was end end_was span net cost riders_changed largest_change rows])
      expect(tags(own)).to eq([ [ "East A", nil ], [ "East B", "gone" ], [ "Blk 9 New Road", "new" ] ])
      expect(own[:rows].first).to include(stop_id: Integer, lat: 1.33, lng: 103.95, was: "07:00", riders: 2)
      expect(own[:rows].second).to include(was: "07:15", now: nil, change: 0, riders: 0)
      expect(own[:rows].last).to include(stop_id: nil, lat: 1.331, lng: 103.94, was: nil, now: own[:time], riders: 1)
      expect(other).to include(route_label: "AM 2", own: false, seats_left: 0)
    end

    it "finds another bus, at the place the office asks for" do
      req = move("R1", 1.36, 103.935)
      data = check(req)
      expect(data).to include(answer: "other_bus", best: bus(2), current: include(route_label: "AM 1", alone: false))
      expect(data[:list].first).to include(route_id: bus(2), own: false, place: 1, places: 2)

      first = check(req, at: { bus(2) => 0, 0 => 5 })[:list].find { it[:route_id] == bus(2) }
      expect(first).to include(place: 0)
      expect(tags(first).first).to eq([ "Blk 9 New Road", "new" ])
      expect(first[:net]).to be > data[:list].first[:net]
      expect(check(req, at: { bus(2) => 99 })[:list].find { it[:route_id] == bus(2) }).to include(place: 2)
      expect(check(req, session: "pm")).to include(session: "PM", plan: include(name: "PM Plan 1"))
      expect(within_tenant(company) { req.sessions.count }).to eq(0) # nothing is stored
    end

    it "says why no bus can take the child" do
      far = check(move("R5", 1.45, 103.70, pm: false))
      expect(far).to include(answer: "no_bus", reason: "long", best: nil)
      expect(far[:list].map { it[:ok] }).to eq([ false, false ])
      expect(far[:list].first[:why].sole).to include(code: "long", max: 60, by: be_positive, minutes: be > 60)

      within_tenant(company) { SchoolRoute.find(bus(2)).update!(student_seats: 2) }
      full = check(move("R1", 1.36, 103.935, pm: false))[:list].find { it[:route_id] == bus(2) }
      expect(full).to include(ok: false, seats_left: -1, why: [ { code: "full" } ])
    end
  end

  it "joins the stop of the same block for a new child" do
    req = request!("new", address: "Blk 101 East Road", postal: "460101", lat: 1.33, lng: 103.95, pm: false, start_on: "2026-11-16")
    data = check(req, at: { bus(1) => 1 }) # a stop that is there already keeps its place
    expect(data).to include(operation: "join", answer: "bus_found", current: nil, best: bus(1))
    best = data[:list].first
    expect(best).to include(joins_stop: true, stop_name: "East A", place: nil, time: "07:00", riders_changed: 0, cost: 0.0, seats_left: 0)
    expect(best[:rows].first).to include(tag: "join", riders: 3)
  end

  it "adds one session and drops the other for a change of service" do
    adds = request!("svc", "R2", old_am: true, old_pm: false, am: true, pm: true, effective_on: "2026-11-16")
    expect(check(adds, session: "PM")).to include(operation: "join", answer: "bus_found", home: { lat: 1.33, lng: 103.95, postal: "460101" })
    expect(error(adds)).to include(status: 422, message: "This request does not change the morning bus", fields: [ include(field: "session") ])

    drops = request!("svc", "R3", old_am: true, old_pm: true, am: true, pm: false, effective_on: "2026-11-16")
    data = check(drops, session: "PM")
    expect(data).to include(operation: "leave", answer: "seat_freed", best: data[:current][:route_id])
    expect(data[:list].sole).to include(route_label: "PM 1", seats_left: 3, time: nil, place: nil, cost: 0.0)
    expect(tags(data[:list].sole)).to eq([ [ "East B", "gone" ], [ "East A", nil ] ])
  end

  it "takes the child off from the day after the last day for a stop" do
    req = request!("stop", "R1", last_on: "2026-11-20")
    data = check(req)
    expect(data).to include(date: "2026-11-20", changes_on: "2026-11-21", operation: "leave", answer: "seat_freed")
    expect(data[:list].sole[:rows].first).to include(name: "East A", tag: "left", riders: 1, was: "07:00", now: "07:00")
    within_tenant(company) { f[:am].update!(effective_to: "2026-11-25") }
    expect(check(req, date: "2026-11-24")).to include(date: "2026-11-24", changes_on: "2026-11-25", no_plan: false)
    expect(check(req, date: "2026-11-25")).to include(changes_on: "2026-11-26", no_plan: true)
  end

  it "answers for another date: the plan in use then, none, or today when the date has passed" do
    req = move("R3", 1.331, 103.94, pm: false)
    later = within_tenant(company) do
      f[:am].update!(effective_to: "2026-11-30")
      plan(f[:school], "am", [ [ "07:00", "07:30", 4, [ [ "Hub", "07:00", 1.33, 103.95, %w[R1 R2 R3] ] ] ] ]).tap { it.update!(effective_from: "2026-12-02") }
    end
    expect(check(req, date: "2026-12-02")).to include(plan: include(id: later.id), current: include(stop_name: "Hub"))
    expect(check(req, date: "2026-12-01")).to include(no_plan: true, answer: "no_plan", plan: nil, plan_digest: nil, current: nil, best: nil, list: [], straight_line_legs: 0, operation: "move")
    expect(check(req, date: "2026-10-05")).to include(date: "2026-10-05", changes_on: "2026-11-02", no_plan: false)
  end

  it "says when the address is not on the map, and counts legs with no road time" do
    expect(check(move("R4", nil, nil, pm: false))).to include(answer: "no_location", no_plan: false, list: [], home: include(lat: nil, lng: nil))
    allow(Roads).to receive(:pairs).and_raise(Faraday::ConnectionFailed, "down")
    expect(check(move("R3", 1.331, 103.94, pm: false))).to include(answer: "same_bus", straight_line_legs: be_positive)
  end

  it "refuses a wrong session, date or place, and a request that is decided" do
    req = move("R3", 1.331, 103.94, pm: false)
    expect(error(req, session: nil)).to include(status: 422, fields: [ include(field: "session", code: "required") ])
    expect(error(req, session: "noon")).to include(status: 422, fields: [ include(field: "session", code: "not_in_list") ])
    expect(error(req, date: "16/11/2026")).to include(status: 422, message: "Enter the date like 2026-11-02")
    [ "1", { bus(1) => "x" }, { bus(1) => -1 }, { bus(1) => { a: 1 } } ].each { |at| expect(error(req, at:)).to include(status: 422, fields: [ include(field: "at") ]) }
    within_tenant(company) { req.update!(status: "Active") }
    expect(error(req)).to include(status: 422, code: "not_open")
    renews = request!("new", "R2", renew: true, postal: "460101", lat: 1.33, lng: 103.95, pm: false, start_on: "2026-11-16")
    expect(error(renews)).to include(status: 422, code: "covered", message: start_with("Child R2 already rides AM 1 and stays on it"))
  end

  it "is for those who may read bus requests, in their own company" do
    req = move("R3", 1.331, 103.94, pm: false)
    sign_in_as(create(:user, company:, permissions: %w[finance]))
    check(req)
    expect(response).to have_http_status(:ok)
    sign_in_as(create(:user, company:, permissions: %w[vehicles]))
    check(req)
    expect(response).to have_http_status(:forbidden)
    sign_in_as(create(:user, company: create(:company), permissions: %w[plans]))
    check(req)
    expect(response).to have_http_status(:not_found)
  end
end
