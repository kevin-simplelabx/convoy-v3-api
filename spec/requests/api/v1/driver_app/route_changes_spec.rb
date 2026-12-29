require "rails_helper"

# V9-D1: a route change in the Driver app: the marks on its first day (card, Trip Details, points), the pointer on the days before, Got It
# (offline time, once, per driver), the bell and push, and "Next stop moved" while the bus is on the way.
RSpec.describe "Driver app route changes" do
  include ActiveJob::TestHelper

  let(:company) { create(:company, name: "SimpleDrive") }
  let(:kumar) { @kumar }
  let(:siti) { @siti }

  # Wed 3 Feb 2027, noon. The change starts Mon 8 Feb.
  before do
    travel_to at(3, 12)
    within_tenant(company) do
      @kumar = create(:driver, name: "Kumar", phone: "+6591234567")
      @siti = create(:driver, name: "Siti", phone: "+6598765432")
      @bus = create(:vehicle, plate: "PD3318K")
      @spare = create(:vehicle, plate: "PD4472H")
      @bus.driver_schedules.create!(driver: @kumar, starts_on: Date.new(2026, 1, 1))
      @spare.driver_schedules.create!(driver: @siti, starts_on: Date.new(2026, 1, 1))
      @admin = create(:user, :admin, company:, name: "Marcus Lim")
      @type = create(:vehicle_type)
      @client = create(:client, name: "St. Stephen's School")
    end
  end

  def at(day, hour = 0, min = 0) = Time.zone.local(2027, 2, day, hour, min)
  def feb(day) = Date.new(2027, 2, day)
  def kid(name, phone, **) = { name:, class_name: "P2", parent_name: "#{name}'s mum", phone:, ** }

  def make(**attrs)
    within_tenant(company) do
      Trips::Save.call(trip: Trip.new, user: @admin, attributes: {
        kind: "school_run", direction: "to_school", client_id: @client.id, title: "SSS AM", starts_on: feb(1), days: [ 1, 2, 3, 4, 5 ], end_mode: "never", price: 50,
        vehicle_requirements_attributes: [ { vehicle_type_id: @type.id, count: 1 } ], vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: @bus.id } ],
        stops_attributes: [
          { position: 0, name: "Blk 1", scheduled_time: "06:45", lat: 1.3300, lng: 103.9300, students_attributes: [ kid("Ann", "91110001"), kid("Hannah", "91110002") ] },
          { position: 1, name: "Blk 2", scheduled_time: "06:52", lat: 1.3400, lng: 103.9400, students_attributes: [ kid("Ryan", "91110003") ] },
          { position: 2, name: "Blk 3", scheduled_time: "07:00", lat: 1.3500, lng: 103.9500, students_attributes: [ kid("Cai", "91110004") ] },
          { position: 3, name: "SSS", scheduled_time: "07:20", lat: 1.3600, lng: 103.9600 }
        ]
      }.merge(attrs)).trip.tap { DriverNotification.delete_all }
    end
  end

  def edit(trip, day, tell: { driver_mode: "now" }, **attributes)
    within_tenant(company) { Trips::SaveFrom.call(trip: Trip.find(trip.id), attributes:, from: feb(day), user: @admin, tell:).route_change }
  end

  # Blk 1 five minutes earlier and Hannah leaves; Blk 2 moves; Ryan changes to a new stop; Zara joins there.
  def big_edit(trip, day = 8, **options)
    one, two, = trip.stops.to_a
    ann, hannah = one.students.to_a
    ryan = two.students.sole
    edit(trip, day, **options, stops_attributes: [
      { id: one.line_id, scheduled_time: "06:40", students_attributes: [ { id: hannah.id, _destroy: true }, { id: ann.id } ] },
      { id: two.line_id, name: "Blk 205", lat: 1.3405, lng: 103.9405, students_attributes: [ { id: ryan.id, _destroy: true }, kid("Dina", "91110009") ] },
      { id: trip.stops[2].line_id, position: 3 }, { id: trip.stops[3].line_id, position: 4 },
      { position: 2, name: "Blk 61", scheduled_time: "06:56", lat: 1.3450, lng: 103.9450, students_attributes: [ kid("Ryan", "91110003"), kid("Zara", "91110006", note: "Comes with her helper") ] }
    ])
  end

  def run_on(trip, day) = within_tenant(company) { TripOccurrence.where(trip_id: trip.id, date: feb(day)).order(:starts_at).first }
  def drive(phone = "91234567") = (@tokens ||= {})[phone] ||= driver_token(phone)
  def card(day, phone: "91234567") = get(api_v1_driver_app_runs_path, params: { date: feb(day) }, headers: as(drive(phone))).then { json[:data].sole }
  def details(run, phone: "91234567") = get(api_v1_driver_app_run_path(run.id), headers: as(drive(phone))).then { json[:data] }
  def got_it(id, phone: "91234567", **params) = post(seen_api_v1_driver_app_route_change_path(id), params:, headers: as(drive(phone)), as: :json)
  def bell(phone = "91234567") = get(api_v1_driver_app_notifications_path, headers: as(drive(phone))).then { json[:data].select { it[:kind].start_with?("route.") } }

  it "marks the first day: times, points, who joins, moves and leaves; never why" do
    trip = make
    change = big_edit(trip)
    d = details(run_on(trip, 8))

    expect(d[:route_change]).to include(id: change.id, from: "2027-02-08", one_day: false, by: "Marcus Lim", at: "2027-02-03T12:00:00.000+08:00", start_time: "06:40", start_was: "06:45",
                                        end_time: "07:20", end_was: nil, last_day: "2027-02-05", more: [], seen_at: nil,
                                        counts: { joins: 2, leaves: 1, moves: 1, stops_added: 1, stops_moved: 1, stops_removed: 0, times: 1 })
    id = d[:passengers].to_h { [ it[:name], it[:id] ] }
    expect(d[:route_change][:joins]).to eq([ { passenger_id: id["Dina"], name: "Dina", level: "P2", position: 1, note: nil },
                                             { passenger_id: id["Zara"], name: "Zara", level: "P2", position: 2, note: "Comes with her helper" } ])
    expect(d[:route_change][:moves]).to eq([ { passenger_id: id["Ryan"], name: "Ryan", level: "P2", position: 2, old_stop_name: "Blk 2", old_position: 1 } ])
    expect(d[:route_change][:leaves]).to eq([ { name: "Hannah", level: "P2", stop_name: "Blk 1", position: 0 } ])
    expect(d[:points].map { it.values_at(:name, :was_at, :was, :is_new) }).to eq([
      [ "Blk 1", "06:45", nil, false ], [ "Blk 205", nil, { name: "Blk 2", lat: 1.34, lng: 103.94 }, false ], [ "Blk 61", nil, nil, true ], [ "Blk 3", nil, nil, false ], [ "SSS", nil, nil, false ]
    ])
  end

  it "points to the change on the days before, not after it, and lists it for Drive and Plan" do
    trip = make
    change = big_edit(trip)
    expect(card(3)).to include(route_change: nil, next_route_change: nil) # this morning's run is missed: nothing on it
    expect(card(4)).to include(route_change: nil, next_route_change: hash_including(id: change.id, from: "2027-02-08", run_id: run_on(trip, 8).id, start_was: "06:45", seen_at: nil))
    expect(json.dig(:meta, :route_changes)).to match([ hash_including(id: change.id, from: "2027-02-08", title: "SSS AM", start_time: "06:40", status: "scheduled") ])
    expect(card(8)).to include(route_change: hash_including(id: change.id), next_route_change: nil)
    expect(card(9)).to include(route_change: nil, next_route_change: nil)
    expect(details(run_on(trip, 9))[:points].map { it[:was_at] }).to all(be_nil)

    get schedule_api_v1_driver_app_runs_path, params: { month: "2027-02" }, headers: as(drive)
    expect(json.dig(:data, :days).select { it[:route_change] }.pluck(:date)).to eq([ "2027-02-08" ])
  end

  it "is not there before it is sent, and is one page for edits of the same day" do
    trip = make
    edit(trip, 8, tell: { driver_mode: "at", driver_at: "2027-02-05T09:00:00+08:00" }, notes: "Gate B")
    expect(card(8)[:route_change]).to be_nil
    travel_to at(5, 9)
    RouteChangeTellJob.perform_now
    @tokens = nil
    expect(card(8)[:route_change]).to include(more: [ { kind: "notes", text: "Notes", was: nil, note: "Added" } ])

    second = edit(trip, 8, stops_attributes: [ { id: trip.stops[2].line_id, scheduled_time: "06:58" } ])
    expect(card(8)[:route_change]).to include(id: second.id, counts: hash_including(times: 1), more: [ hash_including(kind: "notes") ])
    got_it(second.id)
    expect(within_tenant(company) { RouteChangeTrip.where.not(seen_at: nil).count }).to eq(2)
  end

  it "keeps Got It: the phone's time, the first one, and a new one for a later edit" do
    trip = make
    change = big_edit(trip)
    travel_to at(3, 14)
    got_it(change.id, trip_id: run_on(trip, 8).id, seen_at: "2027-02-03T12:40:00+08:00")
    expect(json[:data]).to eq(id: change.id, seen_at: "2027-02-03T12:40:00.000+08:00")
    got_it(change.id, seen_at: "2027-02-03T13:00:00+08:00")
    expect(json.dig(:data, :seen_at)).to eq("2027-02-03T12:40:00.000+08:00")
    expect(card(4).dig(:next_route_change, :seen_at)).to eq("2027-02-03T12:40:00.000+08:00")

    later = edit(trip, 8, notes: "Gate B")
    expect(card(8)[:route_change]).to include(id: later.id, seen_at: nil)
    got_it(later.id, seen_at: "2027-02-09T00:00:00+08:00") # a phone clock that runs fast
    expect(json.dig(:data, :seen_at)).to eq("2027-02-03T14:00:00.000+08:00")
    got_it(later.id, seen_at: "soon")
    expect(response).to have_http_status(:unprocessable_content)
    expect(error_fields.sole).to include(field: "seen_at")
  end

  it "is unknown to a driver of another trip or company, and for a run that is not of the change" do
    trip = make
    change = big_edit(trip)
    got_it(change.id, phone: "98765432")
    expect(response).to have_http_status(:not_found)
    other = make(title: "Other", stops_attributes: trip.stops.map { { position: it.position, name: it.name, scheduled_time: Clock.hm(it.scheduled_time + 300) } })
    got_it(change.id, trip_id: run_on(other, 8).id)
    expect(response).to have_http_status(:not_found)
  end

  it "shows nothing on a cancelled or handed-over run; the relief driver has the marks and their own Got It" do
    trip = make
    change = big_edit(trip)
    got_it(change.id)
    within_tenant(company) { Occurrences::Move.call(occurrence: run_on(trip, 8), vehicle: @spare, scope: "one", user: @admin) }
    @tokens = nil
    expect(card(4)[:next_route_change]).to be_nil
    expect(card(8, phone: "98765432")[:route_change]).to include(id: change.id, seen_at: nil, start_was: "06:45")
    got_it(change.id, phone: "98765432")
    expect(card(8, phone: "98765432").dig(:route_change, :seen_at)).to be_present

    # The whole first day cancelled: the change starts on the next one.
    within_tenant(company) { Occurrences::Edit.new(run_on(trip, 8), @admin).cancel! }
    expect(card(8, phone: "98765432")[:route_change]).to be_nil
    expect(card(9)[:route_change]).to include(id: change.id, from: "2027-02-09")
  end

  it "keeps the line under Important until Got It" do
    trip = make
    change = big_edit(trip)
    expect(bell.sole).to include(kind: "route.changed", important: true, route_changes: [ { id: change.id, from: "2027-02-08", seen_at: nil } ], stops: nil)
    post read_api_v1_driver_app_notification_path(bell.sole[:id]), headers: as(drive)
    expect(bell.sole).to include(read: true, important: true)
    got_it(change.id)
    expect(bell.sole).to include(important: false, route_changes: [ hash_including(seen_at: "2027-02-03T12:00:00.000+08:00") ])
  end

  it "stays Important only until the first day" do
    trip = make
    big_edit(trip)
    travel_to at(9, 12)
    expect(bell.sole).to include(important: false)
  end

  it "has the old times of a shuttle's own run, on the way back too" do
    trip = make(kind: "corporate_shuttle", direction: nil, title: "MBC", route_label: "F", shuttle_return: true, price_by: "all", price_basis: "trip", trip_value: 1,
                price_table: [ { row: "all", col: "all", amount: 50 } ],
                stops_attributes: [ { position: 0, name: "MRT", use: "both" }, { position: 1, name: "Road", use: "both" }, { position: 2, name: "MBC", use: "both" } ],
                runs_attributes: [ { direction: 1, position: 0, times: %w[07:30 07:40 07:55], slots_attributes: [ { slot_no: 1, vehicle_id: @bus.id } ] },
                                   { direction: 1, position: 1, times: %w[08:30 08:40 08:55], slots_attributes: [ { slot_no: 1, vehicle_id: @bus.id } ] },
                                   { direction: 2, position: 0, times: %w[18:00 18:15 18:25], slots_attributes: [ { slot_no: 1, vehicle_id: @bus.id } ] } ])
    late, back = trip.runs.to_a.last(2)
    edit(trip, 8, runs_attributes: [ { id: late.line_id, times: %w[08:45 08:55 09:10] }, { id: back.line_id, times: %w[18:00 18:20 18:25] } ])
    get api_v1_driver_app_runs_path, params: { date: feb(8) }, headers: as(drive)
    expect(json[:data].map { it[:route_change].values_at(:start_was, :end_was).push(it.dig(:route_change, :counts, :times)) }).to eq([ [ nil, nil, 0 ], [ "08:30", "08:55", 3 ], [ nil, nil, 1 ] ])
    expect(json.dig(:meta, :route_changes).size).to eq(1)
    expect(details(within_tenant(company) { TripOccurrence.where(trip_id: trip.id, date: feb(8)).order(:starts_at).last })[:points].pluck(:name, :was_at))
      .to eq([ [ "MBC", nil ], [ "Road", "18:15" ], [ "MRT", nil ] ])
  end

  describe "while the bus is on the way" do
    # Thu 4 Feb, 6:50: the driver left Blk 1 and drives to Blk 2.
    def on_the_way(trip)
      travel_to at(4, 6, 50)
      @tokens = nil
      within_tenant(company) do
        run = run_on(trip, 4)
        run.update_columns(started_at: at(4, 6, 30), driver_seen_at: at(4, 6, 0))
        run.stop_events.create!(position: 0, stop_name: "Blk 1", arrived_at: at(4, 6, 44), departed_at: at(4, 6, 47))
        run
      end
    end

    it "says at once which point ahead moved, with its own sound" do
      trip = make
      put api_v1_driver_app_device_path, params: { device: { platform: "android", push_token: "fcm-kumar" } }, headers: as(drive), as: :json
      on_the_way(trip)
      put api_v1_driver_app_device_path, params: { device: { platform: "android", push_token: "fcm-kumar" } }, headers: as(drive), as: :json
      change = perform_enqueued_jobs(only: PushJob) do
        edit(trip, 4, tell: { driver_mode: "at", driver_at: "2027-02-04T06:55:00+08:00" }, stops_attributes: [ { id: trip.stops[1].line_id, name: "Blk 205", lat: 1.3405, lng: 103.9405 } ])
      end
      line = bell.sole
      expect(line).to include(kind: "route.changed_now", title: "Next stop moved", body: "Blk 205, 80 m from Blk 2.", important: true)
      expect(line[:stops]).to eq([ { position: 1, number: 2, next: true, kind: "moved", name: "Blk 205", at: "06:52", was_at: nil, was: { name: "Blk 2", lat: 1.34, lng: 103.94 }, metres: 80 } ])
      expect(fake_push.sent.sole).to include(title: "Next stop moved", alert: :route, data: hash_including(kind: "route.changed_now", route_change_id: change.id.to_s, route_change_from: "2027-02-04"))

      post read_api_v1_driver_app_notification_path(line[:id]), headers: as(drive)
      expect(bell.sole[:important]).to be(false)
      expect(card(4)[:route_change]).to include(id: change.id, status: "started")
    end

    it "names a later point by its number, and says a new time" do
      trip = make
      on_the_way(trip)
      edit(trip, 4, stops_attributes: [ { id: trip.stops[2].line_id, scheduled_time: "07:05" } ], notes: "Gate B")
      expect(bell.sole.values_at(:title, :body).map { it.tr(" ", " ") }).to eq([ "Point 3, new time", "Blk 3, now 7:05 AM (was 7:00 AM).\nAlso: notes." ])
      edit(trip, 4, stops_attributes: [ { id: trip.stops[2].line_id, scheduled_time: "07:06" }, { id: trip.stops[1].line_id, name: "Blk 205" } ])
      expect(bell.first).to include(title: "Next stop moved")
      expect(bell.first[:body].lines.size).to eq(2)
    end

    it "is an ordinary line when only a point already passed changed" do
      trip = make
      on_the_way(trip)
      edit(trip, 4, stops_attributes: [ { id: trip.stops[0].line_id, name: "Blk 9" } ])
      expect(bell.sole).to include(kind: "route.changed", title: "SSS AM changes from Thu 4 Feb")
    end
  end
end

RSpec.describe "Driver app route changes on a School Bus route" do
  include_context "convoy app child mode"

  let(:adha) { driver_token("91230001") }

  before do
    within_tenant(company) do
      f[:bus].driver_schedules.create!(driver: create(:driver, name: "Adha", phone: "+6591230001"), starts_on: Date.new(2026, 10, 1))
      Occurrences::Sync.call(routes: [ f[:route], f[:pm_route] ])
    end
  end

  def change(route)
    within_tenant(company) do
      base = RouteChanges::Shape.of_route(route, day)
      yield
      change = RouteChanges::Record.call(source: "plan", school_route: route.reload, base:, from: day + 1, user: create(:user, :admin, company:), tell: { driver_mode: "now" })
      RouteChanges::Tell.call(ids: [ change.id ])
      change
    end
  end

  def details(route, date) = get(api_v1_driver_app_run_path(occ(route, date).id), headers: as(adha)).then { json[:data] }

  it "names points by position on an afternoon run, which starts at the school" do
    record = change(f[:pm_route]) do
      first, last = f[:pm_route].stops.to_a
      first.update!(scheduled_time: "14:25")
      SchoolRouteRider.find_by!(school_route: f[:pm_route], rid: "K-9").update!(stop: first)
      last.update!(name: "Blk 13 Chai Chee")
    end
    d = details(f[:pm_route], day + 1)
    expect(d[:route_change]).to include(id: record.id, start_was: nil, end_was: nil, joins: [], leaves: [],
                                        moves: [ { passenger_id: "K-9", name: "Kara Lim", level: "P4", position: 0, old_stop_name: "Blk 11 Chai Chee", old_position: 1 } ])
    expect(d[:points].map { it.values_at(:position, :name, :was_at) << it.dig(:was, :name) }).to eq([
      [ 2, "St. Stephen's School", nil, nil ], [ 0, "Blk 412 Bedok North", "14:30", nil ], [ 1, "Blk 13 Chai Chee", nil, "Blk 11 Chai Chee" ]
    ])
  end

  it "keeps a child who is not riding for one day in Before You Go only" do
    change(f[:route]) { f[:stops][1].update!(scheduled_time: "07:10") }
    within_tenant(company) { f[:school].rider_absences.create!(rid: "E-1", date: day + 1, trip: "both", reason: "sick", reported_by: "Parent") }
    d = details(f[:route], day + 1)
    expect(d[:before_you_go][:not_riding].pluck(:id)).to eq([ "E-1" ])
    expect(d[:route_change]).to include(joins: [], leaves: [], moves: [], counts: hash_including(times: 1))
  end
end
