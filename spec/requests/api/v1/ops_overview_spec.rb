require "rails_helper"

# Ops Overview (V5-D3): each row's trip status in the Driver app's words (Not Started, At Standby Area, On The Way to /
# Going to Point n, Arrived at Point n, Trip Ended) kept apart from the device status (App Not Open, Signed Off Trip,
# No GPS Signal, Online), and the trip details drawer with Locate: stops with planned / done / next, school students as
# counts only, the bus's last position.
RSpec.describe "Ops Overview" do
  let(:company) { create(:company) }
  let(:now) { Time.zone.local(2026, 11, 2, 8, 0) }
  let(:pickup) { [ 1.3000, 103.8000 ] }

  def at(h, m) = Time.zone.local(2026, 11, 2, h, m)

  describe "trip and device status" do
    let!(:runs) do
      within_tenant(company) do
        trip = build(:trip, title: "WEN Shuttle", start_time: "07:00", end_time: "09:00")
        trip.stops = []
        [ [ "Boon Lay MRT", "pu", pickup ], [ "Jurong West Ave 1", "pu", [ 1.3400, 103.7100 ] ], [ "Mapletree Business City", "do", [ 1.2752, 103.7990 ] ] ]
          .each_with_index { |(name, use, (lat, lng)), i| trip.stops.build(position: i, name:, use:, lat:, lng:) }
        trip.save!
        bay = create(:trip, title: "Charter with a bus bay", start_time: "08:20", end_time: "10:00")
        bay.stops.first.update!(lat: pickup[0], lng: pickup[1])
        TripStandby.create!(trip: bay, location: "Jurong bus bay", lat: 1.3100, lng: 103.8000, minutes: 15)

        run = lambda do |n, plate, start, trip: nil, started: nil, signed_in: true, ended: nil|
          trip ||= Trip.find_by!(title: "WEN Shuttle")
          bus = create(:vehicle, plate:)
          driver = create(:driver, name: "Driver #{plate}")
          DriverAppSession.create!(driver:, signed_in_at: now - 2.hours, last_seen_at: now - 1.minute) if signed_in
          TripOccurrence.create!(trip:, client: trip.client, date: now.to_date, start_time: (start.hour * 60) + start.min, end_time: 600,
                                 starts_at: start, ends_at: at(10, 0), kind: "ad_hoc", trip_label: "TID00000#{n}", vehicle: bus, driver:,
                                 run_key: "r#{n}", slot_no: n, started_at: started, ended_at: ended)
        end
        live = lambda do |occ, ago, lat, lng, status: "parked", source: "tracker"|
          VehicleLivePosition.create!(vehicle: occ.vehicle, lat:, lng:, speed_kmh: status == "moving" ? 35 : 0, device_status: status, source:,
                                      recorded_at: now - ago)
        end
        event = ->(occ, pos, **attrs) { occ.stop_events.create!(company_id: company.id, position: pos, **attrs) }

        ready = run.(1, "SBA0001A", at(8, 30))
        live.(ready, 10.seconds, pickup[0] + 0.01, pickup[1], source: "phone")
        run.(2, "SBA0002B", at(8, 10), signed_in: false)
        coming = run.(3, "SBA0003C", at(8, 15), started: now - 10.minutes)
        live.(coming, 10.seconds, pickup[0] + 0.0027, pickup[1], status: "moving")
        standby = run.(4, "SBA0004D", at(8, 20), trip: bay, started: now - 20.minutes)
        OccurrenceLegEvent.create!(occurrence: standby, kind: "standby", trip_leg: standby.trip.standby, arrived_at: now - 5.minutes)
        live.(standby, 20.seconds, 1.3100, 103.8000)
        stopped = run.(5, "SBA0005E", at(7, 30), started: at(7, 20))
        event.(stopped, 0, arrived_at: at(7, 30), departed_at: at(7, 32))
        event.(stopped, 1, arrived_at: at(7, 58))
        live.(stopped, 15.seconds, 1.3400, 103.7100)
        lost = run.(6, "SBA0006F", at(7, 20), started: at(7, 10))
        event.(lost, 0, arrived_at: at(7, 20), departed_at: at(7, 21))
        event.(lost, 1, skipped: true, skipped_at: at(7, 40))
        live.(lost, 7.minutes, 1.3200, 103.7500)
        ended = run.(7, "SBA0007G", at(7, 0), started: at(6, 50), ended: now - 5.minutes)
        [ 0, 1, 2 ].each { event.(ended, it, arrived_at: at(7, 10 + it), departed_at: at(7, 11 + it)) }
        { lost:, ready: }
      end
    end

    before do
      travel_to now
      sign_in_as(create(:user, company:, permissions: %w[vehicles]))
    end

    def rows = json.dig(:data, :rows).index_by { |r| r[:plate] }

    it "gives each row its trip status and device status, and keeps the old app / gps columns" do
      get api_v1_ops_control_path, params: { tab: "all" }
      r = rows
      t = ->(plate) { r[plate][:trip_status] }
      d = ->(plate) { r[plate][:device] }

      expect(t.("SBA0001A")).to include(step: "not_started", app_open: true, points_total: 3, points_done: 0, first_pickup_at: at(8, 30).as_json)
      expect(d.("SBA0001A")).to include(status: "online", urgent: false, source: "phone", moving: false)
      expect(t.("SBA0002B")).to include(step: "not_started", app_open: false)
      expect(d.("SBA0002B")).to include(status: "app_not_open", urgent: true, last_fix_at: nil, moving: nil)

      expect(t.("SBA0003C")).to include(step: "to_point", point_no: 1, stop_name: "Boon Lay MRT", distance_m: 300, eta_at: be_present)
      expect(d.("SBA0003C")).to include(status: "online", source: "tracker", moving: true, last_fix_at: (now - 10.seconds).as_json)

      expect(t.("SBA0004D")).to include(step: "at_standby", report_by: at(8, 5).as_json, point_no: nil)

      expect(t.("SBA0005E")).to include(step: "at_point", point_no: 2, stop_name: "Jurong West Ave 1", points_done: 2, picking_up: nil)

      expect(t.("SBA0006F")).to include(step: "to_point", point_no: 3, stop_name: "Mapletree Business City", points_done: 2, eta_at: nil)
      expect(d.("SBA0006F")).to include(status: "no_gps", urgent: true)

      expect(t.("SBA0007G")).to include(step: "ended", points_done: 3, ended_at: (now - 5.minutes).as_json)
      expect(d.("SBA0007G")).to include(status: "signed_off", urgent: false)

      expect(r["SBA0002B"][:app]).to include(status: "not_logged_in")
      expect(r["SBA0006F"][:gps]).to include(status: "no_signal")
      expect(r.values.map { it[:school] }.uniq).to eq([ false ])
    end

    it "opens the trip details drawer with the stops and Locate" do
      get api_v1_ops_control_run_path(runs[:lost].id)
      d = json[:data]
      expect(d).to include(plate: "SBA0006F", school: false, students: nil, progress: { points_done: 2, points_total: 3, percent: 67 })
      expect(d[:driver]).to include(name: "Driver SBA0006F", phone: be_present)
      expect(d[:vehicle]).to include(plate: "SBA0006F")
      expect(d[:alerts].map { it[:kind] }).to include("gps")
      expect(d[:stops].map { it.values_at(:number, :name, :state, :kind, :skipped) }).to eq(
        [ [ 1, "Boon Lay MRT", "done", "pick_up", false ], [ 2, "Jurong West Ave 1", "done", "pick_up", true ],
          [ 3, "Mapletree Business City", "next", "drop_off", false ] ]
      )
      expect(d[:stops][0]).to include(lat: pickup[0], lng: pickup[1], done_at: at(7, 20).as_json, planned_at: at(7, 20).as_json)
      expect(d[:stops][1][:done_at]).to eq(at(7, 40).as_json)
      # no fresh GPS: about = the planned time
      expect(d[:stops][2][:about_at]).to eq(d[:stops][2][:planned_at])
      expect(d[:position]).to include(lat: 1.32, lng: 103.75, source: "tracker", gps_lost_minutes: 7, recorded_at: (now - 7.minutes).as_json,
                                      google_maps_url: "https://www.google.com/maps/search/?api=1&query=1.320000,103.750000")
    end

    it "gives Locate the Live Map ring of a phone: Location Off with the reason from the driver's Driver app report (V6-B2)" do
      driver = within_tenant(company) { runs[:ready].driver }
      account = DriverAccount.for_phone!(driver.phone).tap(&:link_memberships!)
      account.create_app_status!(shift: true, loc: "perm", perm_location: "off", reported_at: now - 1.minute, loc_since: now - 2.minutes,
                                 received_at: now - 1.minute)
      get api_v1_ops_control_run_path(runs[:ready].id)
      expect(json.dig(:data, :position)).to include(source: "phone", device_status: "location_off", off_shift_since: nil,
                                                    location_off: { reason: "perm", since: (now - 2.minutes).as_json })
      expect(json.dig(:data, :device)).to include(status: "online") # trip / device columns unchanged
    end

    it "only opens runs of today or yesterday in the company, for users with Ops Overview" do
      within_tenant(company) { runs[:lost].update_columns(date: now.to_date - 3) }
      get api_v1_ops_control_run_path(runs[:lost].id)
      expect(response).to have_http_status(:not_found)

      sign_in_as(create(:user, company:, permissions: %w[finance]))
      get api_v1_ops_control_run_path(runs[:lost].id)
      expect(response).to have_http_status(:forbidden)
    end
  end

  describe "a School Bus run" do
    let(:day) { Date.new(2026, 11, 3) }
    let!(:f) do
      within_tenant(company) do
        kumar = create(:driver, name: "Kumar", phone: "+6591234567")
        bus = create(:vehicle, plate: "PD6604E", seats: 40)
        bus.driver_schedules.create!(driver: kumar, starts_on: Date.new(2026, 10, 1))
        school = School.create!(name: "St. Stephen's School", short_name: "SSS", lat: 1.3138, lng: 103.9283)
        year = AcademicYears::Create.call(school:, start_year: 2026, start_month: 1)
        year.terms.second.update!(starts_on: "2026-06-29", ends_on: "2026-11-19")
        %w[S-1 S-2 S-3 S-4].each_with_index do |rid, i|
          school.riders.create!(rid:, name: "Child #{i + 1}", grade: "P#{i + 1}", postal: "46012#{i}", am: true, pm: true, source: "manual")
        end
        am = school.plans.create!(name: "Term 4 AM", session: "am", effective_from: Date.new(2026, 10, 1), in_use: true)
        route = am.routes.create!(number: 1, label: "AM 1", start_time: "06:30", end_time: "07:20", bus_type: "LARGE_40", seats: 40)
        s1 = route.stops.create!(position: 0, name: "Blk 101 Bedok North", scheduled_time: "06:30", lat: 1.3305, lng: 103.9373)
        s2 = route.stops.create!(position: 1, name: "Blk 32 Siglap", scheduled_time: "06:45", lat: 1.3136, lng: 103.9247)
        [ [ s1, "S-1" ], [ s1, "S-2" ], [ s1, "S-4" ], [ s2, "S-3" ] ].each { |s, rid| SchoolRouteRider.create!(school_route: route, stop: s, rid:) }
        route.vehicle_changes.create!(vehicle: bus, effective_from: Date.new(2026, 10, 1))
        school.rider_absences.create!(rid: "S-4", date: day, trip: "both", reason: "sick", reported_by: "Parent")
        DriverAppSession.create!(driver: kumar, signed_in_at: Time.zone.local(2026, 11, 3, 6, 0))
        { route:, bus: }
      end
    end

    before do
      travel_to Time.zone.local(2026, 11, 3, 5, 0)
      within_tenant(company) { Occurrences::Sync.call(routes: SchoolRoute.all.to_a) }
      travel_to Time.zone.local(2026, 11, 3, 6, 50)
      sign_in_as(create(:user, company:, permissions: %w[plans]))
    end

    def occ = within_tenant(company) { f[:route].occurrences.find_by!(date: day) }
    def t(h, m) = Time.zone.local(2026, 11, 3, h, m)

    it "counts students per stop and on board (no names), with the school as the last point" do
      within_tenant(company) do
        o = occ
        o.update_columns(started_at: t(6, 28))
        o.stop_events.create!(position: 0, arrived_at: t(6, 31), departed_at: t(6, 34))
        OccurrencePassenger.create!(occurrence: o, passenger_key: "S-1", state: "boarded", boarded_at: t(6, 32), marked_by: "Kumar")
        OccurrencePassenger.create!(occurrence: o, passenger_key: "S-2", state: "not_boarded", marked_by: "Kumar")
        VehicleLivePosition.create!(vehicle: f[:bus], lat: 1.3250, lng: 103.9320, speed_kmh: 30, device_status: "moving", source: "phone",
                                    recorded_at: t(6, 49) + 40)
      end

      get api_v1_ops_control_run_path(occ.id)
      d = json[:data]
      expect(d).to include(school: true, progress: { points_done: 1, points_total: 3, percent: 33 })
      expect(d[:trip_status]).to include(step: "to_point", point_no: 2, stop_name: "Blk 32 Siglap", points_done: 1, points_total: 3, eta_at: be_present)
      expect(d[:device]).to include(status: "online", source: "phone", moving: true)
      s = d[:stops]
      expect(s.map { it.values_at(:name, :state, :kind, :school) }).to eq(
        [ [ "Blk 101 Bedok North", "done", "pick_up", false ], [ "Blk 32 Siglap", "next", "pick_up", false ],
          [ "St. Stephen's School", "upcoming", "drop_off", true ] ]
      )
      expect(s.map { it[:students] }).to eq([ { expected: 2, boarded: 1, no_show: 1 }, { expected: 1, boarded: 0, no_show: 0 }, nil ])
      expect(s[1][:about_at]).to be_present
      expect(d[:students]).to eq(total: 3, boarded: 1, on_board: 1, no_show: 1, not_riding: 1, all_dropped_off: false)
      expect(json.to_s).not_to include("Child 1")

      # At Point 2: picking up the children of that stop
      within_tenant(company) { occ.stop_events.create!(position: 1, arrived_at: t(6, 49)) }
      get api_v1_ops_control_path, params: { tab: "all" }
      row = json.dig(:data, :rows).find { it[:plate] == "PD6604E" }
      expect(row[:trip_status]).to include(step: "at_point", point_no: 2, stop_name: "Blk 32 Siglap", picking_up: 1)
    end
  end
end
