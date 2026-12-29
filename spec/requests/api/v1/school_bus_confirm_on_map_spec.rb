require "rails_helper"

# School Bus › Requests › confirming from Review on Map (V9-E2 / E3): the bus picked per session, the seat held until the parent
# agrees or pays, the route plan and the route changes (who is told when) written in one step, Tell Now, See on Route Plans.
RSpec.describe "School Bus requests confirmed on the map" do
  include_context "with bus request plans"

  let(:d16) { Date.new(2026, 11, 16) } # Mon; today is Mon 2 Nov, 9:00 AM

  # A bus with a driver on every route; the runs are on the Scheduler.
  let!(:drivers) do
    within_tenant(company) do
      f[:year].terms.last.update!(starts_on: "2026-09-01", ends_on: "2026-12-18")
      list = [ f[:am], f[:pm] ].flat_map { it.routes.to_a }.to_h do |route|
        bus = create(:vehicle, plate: "PC#{route.label.delete(' ')}A")
        driver = create(:driver, name: "Driver #{route.label}")
        bus.driver_schedules.create!(driver:, starts_on: Date.new(2026, 1, 1))
        route.vehicle_changes.create!(vehicle: bus, effective_from: Date.new(2026, 10, 1))
        [ route.label, driver ]
      end
      Occurrences::Sync.call(routes: SchoolRoute.pluck(:id), from: Date.new(2026, 11, 2))
      DriverNotification.delete_all
      list
    end
  end

  def tenant(&) = within_tenant(company, &)
  def route(label, date = d16)
    tenant do
      session = label[0, 2].downcase
      p = f[:school].plans.where(session:, in_use: true).find { it.effective_from <= date && (it.effective_to.nil? || it.effective_to >= date) }
      p.routes.find { it.label == label }
    end
  end

  def riders(label, date = d16) = tenant { route(label, date).stops.map { [ it.name, it.riders.map(&:rid).sort ] } }
  def pm_bus = route("PM 1", Date.current).id
  def confirm(req, **params) = post(confirm_change_api_v1_bus_request_path(req), params: { amount: 180, stop: "Blk 9 New Road", **params }, as: :json)
  def fields = json.dig(:error, :fields).to_h { [ it[:field], it[:message] ] }
  def changes = tenant { RouteChange.order(:id).map { |c| [ c.school_route.label, c.from_on, c.items.map(&:kind).uniq.sort ] } }
  def bell = tenant { DriverNotification.order(:id).map { [ it.driver.name, it.kind ] } }
  def queries(&)
    list = []
    sub = ActiveSupport::Notifications.subscribe("sql.active_record") { |e| list << e.payload[:sql] unless e.payload[:name].in?([ "SCHEMA", "CACHE" ]) }
    yield
    list
  ensure
    ActiveSupport::Notifications.unsubscribe(sub)
  end

  describe "a change of address" do
    it "goes on the bus and place picked, tells each side at its time, and says where to look" do
      req = move("R1", 1.36, 103.935, pm: false)
      confirm(req, pick: { AM: { route_id: bus(1), place: 0 } }, tell: { driver_mode: "at", driver_at: "2026-11-10T18:00:00+08:00", others_mode: "now" })
      d = json[:data]
      expect(d).to include(status: "Active", check: hash_including(code: "on_routes", label: "On the Route Plans", summary: "AM AM 1, Blk 9 New Road"))
      expect(riders("AM 1")).to eq([ [ "Blk 9 New Road", %w[R1] ], [ "East A", %w[R2] ], [ "East B", %w[R3] ] ]) # not the best bus, not its best place
      expect(riders("AM 1", d16 - 1)).to eq([ [ "East A", %w[R1 R2] ], [ "East B", %w[R3] ] ])
      expect(d[:places].sole).to include(session: "AM", operation: "move", route: "AM 1", route_id: route("AM 1").id, kind: "new", stop: "Blk 9 New Road", place: 0)
      expect(d[:on_plan]).to eq(session: "AM", date: "2026-11-16", plan_id: route("AM 1").school_plan_id, route_id: route("AM 1").id)

      expect(changes.map { it.first(2) }).to eq([ [ "AM 1", d16 ] ])
      expect(d[:tell]).to include(after: nil, can_tell_now: true, driver: { state: "waiting", at: "2026-11-10T18:00:00.000+08:00" }, others: nil) # nobody else's time changes
      expect(d[:can]).to include(tell_now: true)
      tenant do
        expect(RouteChange.sole).to have_attributes(source: "bus_request", bus_request_id: req.id, created_by_id: user.id, from_on: d16, driver_sent_at: nil)
        expect(bell).to eq([])
      end

      post tell_now_api_v1_bus_request_path(req)
      expect(json.dig(:data, :tell)).to include(can_tell_now: false, driver: hash_including(state: "told", count: 1))
      expect(bell).to eq([ [ "Driver AM 1", "route.changed" ] ])
      post tell_now_api_v1_bus_request_path(req)
      expect(json[:error]).to include(code: "not_waiting", message: "Everyone has been told already")
    end

    it "moves to another bus: both drivers hear, the bus that loses the child keeps its times, the other session stays" do
      req = move("R1", 1.36, 103.935, pm: false)
      confirm(req)
      expect(json.dig(:data, :places).sole).to include(route: "AM 2")
      expect(changes).to contain_exactly([ "AM 1", d16, [ "leaves" ] ], [ "AM 2", d16, include("joins", "stop_added") ])
      expect(riders("PM 1")).to eq([ [ "East B", %w[R3] ], [ "East A", %w[R1] ] ])
      # Told on the last working day before, 9:00 AM; no other parent's child changes on AM 1.
      expect(tenant { RouteChange.all.map(&:tell_driver_at).uniq }).to eq([ Time.zone.local(2026, 11, 13, 9) ])
      by = tenant { RouteChange.all.index_by { it.school_route.label } }
      expect(by["AM 1"]).to have_attributes(others: nil, families: 0)
      expect(by["AM 2"]).to have_attributes(others: "parents", others_mode: "now", families: 1) # R4 is picked up earlier; the new child's own parent is not counted
      expect(json.dig(:data, :tell, :others)).to include(state: "told", families: 1)
    end

    it "names what is wrong with the pick, the times and the reason" do
      tenant { f[:am].routes.second.update!(student_seats: 2) }
      req = move("R1", 1.36, 103.935, pm: false)
      confirm(req, pick: { AM: { route_id: bus(2) } })
      expect(json.dig(:error, :fields)).to eq([ { field: "pick.AM.route_id", code: "full", message: "AM 2 cannot take the child: no free seat. Pick another bus" } ])
      confirm(req, pick: { AM: { route_id: 0 } })
      expect(fields).to eq("pick.AM.route_id" => "The morning bus picked does not run on 16/11/2026. Pick one from the list")
      confirm(req, pick: { PM: { route_id: pm_bus } })
      expect(fields).to eq("pick.PM" => "This request does not change the afternoon bus")
      confirm(req, pick: { AM: { route_id: bus(1), place: "top" } })
      expect(fields.keys).to eq([ "pick.AM.place" ])
      confirm(req, tell: { driver_at: "2026-11-16T06:00:00+08:00" })
      expect(fields).to eq("tell.driver_at" => "Pick a time to tell them between now and the day before the change")
      confirm(req, tell: { others_mode: "later" })
      expect(json.dig(:error, :fields).sole).to include(field: "tell.others_mode", code: "not_in_list")
      expect(tenant { [ req.reload.status, f[:school].plans.count, RouteChange.count ] }).to eq([ "Requested", 2, 0 ])
    end

    it "is refused when no bus can take the child, and confirmed without a plan on the date" do
      far = move("R5", 1.45, 103.70, pm: false)
      confirm(far)
      expect(json.dig(:error, :fields)).to eq([ { field: "pick.AM", code: "no_bus", message: "No bus can take the morning trip. Pick another date, change the route, or decline" } ])

      tenant { f[:am].update!(effective_to: "2026-11-10") }
      confirm(move("R3", 1.331, 103.94, pm: false))
      expect(json[:data]).to include(status: "Active", places: [], on_plan: nil, tell: nil,
                                     planned: hash_including(ok: false, lines: [ "No AM route plan in use on 16/11/2026. Add the child when planning" ]))
    end

    it "holds the seat on the picked bus while the parent decides, then puts the child there and tells the drivers then" do
      tenant { f[:am].routes.first.update!(student_seats: 4) } # one seat free
      req = move("R4", 1.331, 103.94, pm: false)
      confirm(req, amount: 260, pick: { AM: { route_id: bus(1) } }, tell: { driver_at: "2026-11-05T09:00:00+08:00", others_mode: "none" })
      expect(json[:data]).to include(status_label: "Waiting for Parent", on_plan: nil, planned: nil, places: [ hash_including(route: "AM 1") ],
                                     tell: hash_including(after: "agree", can_tell_now: false, driver: { state: "waiting", mode: "at", at: "2026-11-05T09:00:00.000+08:00" }))
      expect([ riders("AM 1").flat_map(&:last), changes ]).to eq([ %w[R1 R2 R3], [] ])
      expect(json.dig(:data, :route_fit, :AM, :alts).sole).to include(label: "AM 1", free: 1) # its own seat does not count against it
      other = move("R5", 1.331, 103.94, pm: false)
      get move_check_api_v1_bus_request_path(other), params: { session: "AM" }
      expect(json[:data][:list].find { it[:route_id] == bus(1) }).to include(ok: false, seats_left: -1)

      travel_to Time.zone.local(2026, 11, 6, 9, 0) # past the time picked: now
      tenant { BusRequests::Agree.call(BusRequest.find(req.id), yes: true) }
      expect(riders("AM 1").flat_map(&:last)).to contain_exactly("R1", "R2", "R3", "R4")
      expect(bell).to contain_exactly([ "Driver AM 1", "route.changed" ], [ "Driver AM 2", "route.changed" ])
      get api_v1_bus_request_path(req)
      expect(json.dig(:data, :tell)).to include(after: nil, driver: hash_including(state: "told"))
      expect(tenant { RouteChange.first.created_by }).to eq(user)
    end

    it "writes nothing when a part of it fails" do
      req = move("R3", 1.331, 103.94, pm: false)
      allow(RouteChanges::Record).to receive(:call).and_raise(ActiveRecord::StatementInvalid, "down")
      expect { tenant { BusRequests::ConfirmChange.call(BusRequest.find(req.id), amount: 180, note: nil, stop: "Blk 9", user:) } }.to raise_error(ActiveRecord::StatementInvalid)
      expect(tenant { [ req.reload.status, req.fare_offers.count, f[:school].plans.count, req.sessions.count(&:picked?) ] }).to eq([ "Requested", 0, 2, 0 ])
    end

    it "confirms a request whose bus answers were written after it was read" do
      req = move("R3", 1.331, 103.94, pm: false)
      tenant do
        old = BusRequest.includes(:sessions).find(req.id)
        BusRequestAnswersJob.perform_now(f[:school].id)
        BusRequests::ConfirmChange.call(old, amount: 180, note: nil, stop: "Blk 9", user:)
        expect(old.sessions.reload.sole).to have_attributes(picked_route_label: "AM 1", answer: "same_bus")
      end
    end

    it "refuses a request someone else answered a moment before" do
      req = move("R3", 1.331, 103.94, pm: false)
      old = tenant { BusRequest.find(req.id) }
      confirm(req)
      expect { tenant { BusRequests::ConfirmChange.call(old, amount: 180, note: nil, stop: "Blk 9", user:) } }.to raise_error(ApplicationService::Error, /was changed a moment ago/)
    end
  end

  describe "the drivers of a plan split on a date" do
    it "hear only what is new for them: nothing for the routes that stay the same" do
      req = move("R3", 1.331, 103.94, pm: false, effective_on: "2026-11-03") # tomorrow
      perform_enqueued_jobs { confirm(req) }
      expect(tenant { TripOccurrence.where(date: "2026-11-03", status: "scheduled").map { it.school_route.plan.effective_from } }.uniq.size).to eq(2) # AM: the new version; PM: untouched
      expect(bell).to eq([ [ "Driver AM 1", "route.changed" ] ])
    end

    it "keep one change per date: a request on an earlier date is not told again with the later one" do
      confirm(move("R3", 1.331, 103.94, pm: false, effective_on: "2026-11-23"), stop: "Later Stop")
      later = tenant { RouteChange.sole }
      confirm(move("R2", 1.331, 103.945, pm: false, effective_on: "2026-11-16"), stop: "Earlier Stop", pick: { AM: { route_id: bus(1) } })
      expect(tenant { later.reload.shape_now["stops"].pluck("name") }).to include("Earlier Stop", "Later Stop")
      net = tenant { RouteChanges::Diff.call(later.base, later.shape_now) }
      expect(net.items.to_json).to include("Later Stop")
      expect(net.items.to_json).not_to include("Earlier Stop")
    end
  end

  describe "a change of service and a stop" do
    it "finds a bus for the added session, and takes the child off a dropped one" do
      req = request!("svc", "R2", old_am: true, old_pm: false, am: true, pm: true, effective_on: "2026-11-16")
      confirm(req, pick: { PM: { route_id: pm_bus } }, stop: nil)
      expect(json.dig(:data, :places)).to eq([ { session: "PM", operation: "join", route_id: route("PM 1").id, route: "PM 1", kind: "fits", stop: "East A", place: nil, delta_minutes: "0.0" } ])
      expect(changes).to eq([ [ "PM 1", d16, [ "joins" ] ] ])

      drop = request!("svc", "R3", old_am: true, old_pm: true, am: true, pm: false, effective_on: "2026-11-16")
      confirm(drop, stop: nil)
      expect(json[:data]).to include(check: hash_including(summary: "PM off PM 1"), places: [ hash_including(operation: "leave", kind: "off", stop: nil) ])
      expect(riders("PM 1")).to eq([ [ "East A", %w[R1 R2] ] ])
      expect(changes.sole.last).to include("joins", "leaves", "stop_removed") # the same route from the same day: one change
      expect(tenant { drop.route_changes.reload.to_a }).to eq(tenant { req.route_changes.reload.to_a })
    end

    it "changes the route the day after the last day" do
      req = request!("stop", "R1", last_on: "2026-11-20", earliest_on: "2026-11-20")
      post confirm_stop_api_v1_bus_request_path(req), params: { last_on: "2026-11-20", tell: { driver_mode: "now" } }, as: :json
      expect(json[:data]).to include(status: "Stopping", on_plan: hash_including(session: "AM", date: "2026-11-21"), tell: hash_including(driver: hash_including(state: "told")))
      expect([ riders("AM 1", Date.new(2026, 11, 20)), riders("AM 1", Date.new(2026, 11, 21)) ].map { it.first.last }).to eq([ %w[R1 R2], %w[R2] ])
      expect(changes).to contain_exactly([ "AM 1", Date.new(2026, 11, 21), [ "leaves" ] ], [ "PM 1", Date.new(2026, 11, 21), include("leaves") ])
      expect(tenant { DriverNotification.pluck(:params).to_json }).not_to include("Child R1") # never who leaves, or why
    end
  end

  it "tells the regular drivers of a change past the runs already planned" do
    req = request!("stop", "R1", last_on: "2027-03-12", earliest_on: "2026-12-02")
    post confirm_stop_api_v1_bus_request_path(req), params: { last_on: "2027-03-12", tell: { others_mode: "none" } }, as: :json
    expect(json.dig(:data, :tell)).to include(driver: { state: "waiting", at: "2027-03-12T09:00:00.000+08:00" })
  end

  it "has nobody to tell for a renewal or a change of the CCA bus only" do
    cca = request!("svc", "R1", old_am: true, old_pm: true, am: true, pm: true, cca: true, effective_on: "2026-11-16")
    confirm(cca, amount: 260, stop: nil)
    expect(json[:data]).to include(status: "Accepted", tell: nil, places: [])
    tenant { BusRequests::Agree.call(BusRequest.find(cca.id), yes: true) }
    expect(tenant { [ cca.reload.status, RouteChange.count ] }).to eq([ "Active", 0 ])
  end

  describe "a new student" do
    let(:fresh) { request!("new", child_name: "Tan Mei", address: "Blk 130 West Road", postal: "460130", lat: 1.33, lng: 103.93, start_on: "2026-11-16", level: "P1") }

    def accept(req, **params) = post(accept_api_v1_bus_request_path(req), params: { amount: 200, start_on: "2026-11-16", note: "No Bus Fares yet", **params }, as: :json)

    it "goes on the plans once the first invoice is paid, on the buses picked; nothing changes before" do
      accept(fresh, pick: { AM: { route_id: bus(2), place: 2 }, PM: { route_id: pm_bus } }, stop: "West Road")
      expect(json[:data]).to include(status: "Accepted", check: hash_including(code: "seat_held", summary: "AM AM 2, West Road | PM PM 1, East B"), planned: nil,
                                     tell: hash_including(after: "pay"))
      expect([ changes, tenant { f[:school].plans.count } ]).to eq([ [], 2 ])

      post record_payment_api_v1_bus_request_path(fresh), params: { method: "PayNow" }, as: :json
      expect(json[:data]).to include(status: "Active", planned: hash_including(ok: true))
      expect(riders("AM 2")).to eq([ [ "North A", %w[R4] ], [ "North B", %w[R5] ], [ "West Road", %w[M-0001] ] ])
      expect(changes.map(&:first)).to contain_exactly("AM 2", "PM 1")
    end

    it "is Active and on the plans at once when the school pays, without a first invoice" do
      tenant do
        SchoolSetup.lock!(school: f[:school], year: f[:year], section: :calendar, user:)
        FareTables::Save.call(f[:year], { payer: "school", basis: "distance", trip: "both", cycle: "month", months: (1..11).to_a, distribution: "bill", one_way: { type: "custom" },
                                          tiers: [ { fare: 150, one_way_fare: 90 } ], bill_to: { name: "Hill School", email: "a@hill.sg" } }, user:)
      end
      accept(fresh, amount: 150)
      expect(json[:data]).to include(status: "Active", first_bill: nil, planned: hash_including(ok: true), quote: hash_including(amount: "150.0", answer_by: nil))
      expect(json.dig(:data, :events).pluck(:text)).to include("Accepted at S$150.00 a month (No Bus Fares yet). The school pays, so there is no first invoice. Service is active")
      expect(riders("AM 1").flat_map(&:last)).to include("M-0001")
    end

    it "is accepted with others on the best bus, with the Families read once" do
      reqs = Array.new(3) do |i|
        family = Household.create!(name: "Family #{i}", postal: "460101", block: "1", street: "East Ave", created_by: create(:app_account))
        request!("new", child_name: "Child #{i}", address: "Blk 101", postal: "460101", lat: 1.33, lng: 103.95, pm: false, start_on: "2026-11-16", estimate: 200, household: family)
      end
      sql = queries { post accept_api_v1_school_bus_requests_path(f[:school]), params: { ids: reqs.map(&:id) }, as: :json }
      expect(json[:data]).to eq(updated: 3, no_bus: [ { id: reqs[2].id, child_name: "Child 2", sessions: [ "AM" ] } ])
      expect(sql.grep(/SELECT "households"\.\* FROM "households" WHERE "households"\."id" IN/).size).to eq(1)
      expect(tenant { reqs.map { |r| r.reload.sessions.filter_map(&:picked_route_label) } }).to eq([ [ "AM 1" ], [ "AM 2" ], [] ])
    end
  end

  it "lists the fare difference, the places and who was told in the same number of queries for one request or many" do
    confirm(move("R1", 1.36, 103.935, pm: false))
    list = -> { get api_v1_school_bus_requests_path(f[:school]), params: { kind: "adr" } }
    list.call
    expect(json[:data].sole).to include(fare: { current: "200.0", new: "180.0", difference: "-20.0", unit: "month", accepted: nil }, places: [ hash_including(route: "AM 2") ],
                                        on_plan: be_present, tell: hash_including(can_tell_now: true))
    one = queries(&list).size
    confirm(move("R2", 1.331, 103.945, pm: false))
    confirm(move("R3", 1.331, 103.94, pm: false))
    expect(queries(&list).size).to eq(one)
  end

  it "says when the drivers would be told, for the panel" do
    get move_check_api_v1_bus_request_path(move("R1", 1.36, 103.935, pm: false)), params: { session: "AM" }
    expect(json.dig(:data, :tell_driver_at)).to eq("2026-11-13T09:00:00+08:00")
    get move_check_api_v1_bus_request_path(move("R2", 1.36, 103.935, pm: false)), params: { session: "AM", date: "2026-11-02" }
    expect(json.dig(:data, :tell_driver_at)).to be_nil
  end
end
