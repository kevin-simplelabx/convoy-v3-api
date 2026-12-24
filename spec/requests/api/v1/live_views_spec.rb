require "rails_helper"

# V5-D1: Live Ops — views per client as tabs (own private + shared), add / edit / delete by anyone who sees the view (Q10b),
# tab order + last tab per user, and one view's board today (statuses, attention, KPIs, tabs, filters, rows, map) + drawer.
# Now is Sunday 20/12/2026 09:00.
RSpec.describe "Live Ops views" do
  let(:company) { create(:company) }
  let(:now) { Time.zone.local(2026, 12, 20, 9, 0) }
  let(:ops) { create(:user, company:, name: "Ops One", permissions: %w[vehicles]) }
  let(:planner) { create(:user, company:, name: "Planner", permissions: %w[plans]) }
  let!(:f) do
    within_tenant(company) do
      google = create(:client, name: "Google")
      other = create(:client, name: "Mapletree")
      person = create(:client, name: "Jane Tan", kind: :individual, phone: "+6591234567")
      main = create(:client, name: "Main Co", kind: :transport_company)
      school = School.create!(name: "St. Stephen's School", short_name: "SSS", lat: 1.3138, lng: 103.9283)
      hq = google.sites.create!(name: "Google Asia Pacific")
      campus = google.sites.create!(name: "SSS campus", school:)
      bus1 = create(:vehicle, plate: "SG1001A", make: "Toyota", model: "Hiace")
      bus2 = create(:vehicle, plate: "SG2002B")
      bus3 = create(:vehicle, plate: "SG3003C")
      ali = create(:driver, name: "Ali", phone: "+6591110001")
      ben = create(:driver, name: "Ben", phone: "+6591110002")
      stops = [ { position: 0, name: "Changi Business Park", use: "pu", lat: 1.3340, lng: 103.9620, address: "1 Changi Business Park" },
                { position: 1, name: "Google Pasir Panjang", use: "do", lat: 1.2760, lng: 103.7990 } ]
      shuttle = create(:trip, client: google, title: "Google Changi", client_site: hq, stops_attributes: stops)
      shuttle.update_columns(kind: "corporate_shuttle", route_label: "Changi Loop")
      google.update!(main_contractor: main) # V7-R1: Google is also Main Co's End Customer (a managed one), matched by its party row
      sub = create(:trip, client: main, client_end_customer: google, title: "Main Co for Google", start_time: "10:30", end_time: "11:00")
      theirs = create(:trip, client: other, title: "Mapletree run")
      dry = create(:trip, client: google, title: "Dry", kind: :dry_run)

      plan = school.plans.create!(name: "Term 4 AM", session: "am", effective_from: Date.new(2026, 10, 1), in_use: true)
      route = plan.routes.create!(number: 1, label: "AM 1", start_time: "06:30", end_time: "07:20", bus_type: "LARGE_40", seats: 40)
      route.stops.create!(position: 0, name: "Blk 101 Bedok North", scheduled_time: "06:30", lat: 1.3305, lng: 103.9373)

      run = lambda do |slot, from, to, trip: shuttle, kind: "corporate_shuttle", **attrs|
        TripOccurrence.create!(trip:, client: trip&.client, date: now.to_date, start_time: (from.hour * 60) + from.min, end_time: (to.hour * 60) + to.min,
                               starts_at: from, ends_at: to, kind:, trip_label: "TID#{slot}", run_key: "k#{slot}", slot_no: slot, **attrs)
      end
      r1 = run.(1, at(7, 0), at(8, 0), vehicle: bus1, driver: ali)
      r2 = run.(2, at(8, 30), at(10, 0), vehicle: bus2, driver: ben, started_at: at(8, 25), pax: 12)
      run.(2, at(8, 30), at(10, 0), vehicle: bus2, driver: ben, part: 2) # handover leg B: left out
      r3 = run.(3, at(9, 20), at(10, 0), vehicle: bus3)
      r4 = run.(4, at(9, 45), at(10, 30))
      r5 = run.(5, at(12, 0), at(13, 0), vehicle: bus1, driver: ali, shift_minutes: 15)
      r6 = run.(6, at(10, 0), at(11, 0), vehicle: bus1, driver: ali, status: "cancelled")
      run.(7, at(10, 0), at(11, 0), status: "removed")
      s1 = run.(1, at(10, 30), at(11, 0), trip: sub, kind: "ad_hoc", vehicle: bus1, driver: ali)
      run.(1, at(9, 0), at(10, 0), trip: theirs, kind: "ad_hoc", vehicle: bus3)
      run.(1, at(9, 0), at(10, 0), trip: dry, kind: "dry_run", vehicle: bus3)
      sr = TripOccurrence.create!(school_route: route, date: now.to_date, start_time: 390, end_time: 440, starts_at: at(6, 30), ends_at: at(7, 20),
                                  kind: "school_route", trip_label: "SSS AM 1", run_key: "sr1", vehicle: bus3, driver: ben)
      VehicleLivePosition.create!(vehicle: bus2, lat: 1.30, lng: 103.85, speed_kmh: 40, heading: 90, device_status: "moving", source: "phone",
                                  recorded_at: now - 30.seconds)
      { google:, other:, person:, main:, hq:, campus:, school:, bus1:, r1:, r2:, r3:, r4:, r5:, r6:, s1:, sr: }
    end
  end

  def at(h, m) = Time.zone.local(2026, 12, 20, h, m)


  before { travel_to now }

  def add(**attrs)
    post api_v1_live_views_path, params: { client_id: f[:google].id, **attrs }, as: :json
    expect(response).to have_http_status(:created), json.inspect
    json[:data]
  end

  def board(view, **params)
    get board_api_v1_live_view_path(view[:id]), params: params
    expect(response).to have_http_status(:ok), json.inspect
    json[:data]
  end

  def key(occ) = occ.decorate.key

  describe "views and prefs" do
    before { sign_in_as(ops) }

    it "adds a view for a corporate or school client only, name defaults to the client, share me by default" do
      [ f[:person], f[:main] ].each do |c|
        post api_v1_live_views_path, params: { client_id: c.id }, as: :json
        expect(response).to have_http_status(:unprocessable_content)
        expect(json.dig(:error, :message)).to include("corporate or school client")
      end
      post api_v1_live_views_path, params: { client_id: f[:google].id, share: "team" }, as: :json
      expect(response).to have_http_status(:unprocessable_content)

      v = add(name: "  ")
      expect(v).to include(name: "Google", share: "me", client: { id: f[:google].id, name: "Google", archived: false }, mine: true, can_edit: true,
                           created_by: { id: ops.id, name: "Ops One" }, lock_version: 0)
      expect(add(name: "Google Shuttles", share: "all")[:name]).to eq("Google Shuttles")
    end

    it "shows private views to their maker only; anyone who sees a view may edit or delete it; Convoy Admin reads shared ones" do
      mine = add(name: "Mine")
      shared = add(name: "Shared", share: "all")

      sign_in_as(planner)
      get api_v1_live_views_path
      expect(json[:data].map { it[:name] }).to eq([ "Shared" ])
      expect(json[:data].first).to include(mine: false, can_edit: true)
      get api_v1_live_view_path(mine[:id])
      expect(response).to have_http_status(:not_found)
      get board_api_v1_live_view_path(mine[:id])
      expect(response).to have_http_status(:not_found)
      patch api_v1_live_view_path(shared[:id]), params: { name: "Shared by all", lock_version: 0 }, as: :json
      expect(response).to have_http_status(:ok)
      patch api_v1_live_view_path(shared[:id]), params: { name: "Late", lock_version: 0 }, as: :json
      expect(response).to have_http_status(:conflict)
      expect(within_tenant(company) { LiveView.find(shared[:id]).audits.last.user }).to eq(planner)

      sign_in_as(create(:user, company:))
      get api_v1_live_views_path
      expect(response).to have_http_status(:forbidden)

      sign_in_as(create(:user, :convoy_admin))
      patch api_v1_session_path, params: { company_id: company.id }, as: :json
      get api_v1_live_views_path
      expect(json[:data].map { it[:name] }).to eq([ "Shared by all" ])
      expect(json[:data].first[:can_edit]).to be(false)
      get board_api_v1_live_view_path(shared[:id])
      expect(response).to have_http_status(:ok)
      delete api_v1_live_view_path(shared[:id])
      expect(response).to have_http_status(:forbidden)

      sign_in_as(planner)
      delete api_v1_live_view_path(shared[:id]), params: { lock_version: 1 }, as: :json
      expect(response).to have_http_status(:no_content)
      expect(within_tenant(company) { [ LiveView.count, TripOccurrence.count ] }).to eq([ 1, 12 ])
    end

    it "keeps the tab order and last tab per user; a new view opens next time; unknown ids are dropped" do
      a = add(name: "A")
      b = add(name: "B", share: "all")
      c = add(name: "C")
      get api_v1_live_views_path
      expect(json[:meta]).to include(last_view_id: c[:id], view_ids: [ a[:id], b[:id], c[:id] ])

      private_of_other = within_tenant(company) { LiveView.create!(client: f[:google], name: "Theirs", created_by: planner) }
      put prefs_api_v1_live_views_path, params: { view_ids: [ c[:id], private_of_other.id, a[:id] ], last_view_id: a[:id] }, as: :json
      expect(json[:data]).to eq(view_ids: [ c[:id], a[:id] ], last_view_id: a[:id])
      get api_v1_live_views_path
      expect(json[:data].map { it[:name] }).to eq(%w[C A B])
      expect(json[:meta][:last_view_id]).to eq(a[:id])

      put prefs_api_v1_live_views_path, params: { last_view_id: private_of_other.id }, as: :json
      expect(json[:data]).to eq(view_ids: [ c[:id], a[:id] ], last_view_id: nil)

      d = add(name: "D")
      get api_v1_live_views_path
      expect(json[:data].map { it[:name] }).to eq(%w[C A D B])
      expect(json[:meta][:last_view_id]).to eq(d[:id])
    end

    it "lists the clients a view can watch with their trips today" do
      get clients_api_v1_live_views_path
      expect(response).to have_http_status(:ok)
      expect(json[:data].map { it[:name] }).to eq(%w[Google Mapletree])
      # 8 Google runs (shuttle 1–6 incl. cancelled, Main Co's for Google, the SSS route via the campus site)
      expect(json[:data].first).to include(name: "Google", school: true, sites: 2, trips_today: 8)
      expect(json[:data].last).to include(name: "Mapletree", school: false, sites: 0, trips_today: 1)
    end
  end

  describe "board" do
    before { sign_in_as(ops) }

    let(:view) { add(name: "Google Shuttles", share: "all") }

    it "takes the client's own, sub-contracted (Service For) and school runs; statuses, attention, KPIs, tab counts" do
      data = board(view)
      expect(data[:client]).to eq(id: f[:google].id, name: "Google", school: true, archived: false)
      rows = data[:rows].index_by { it[:key] }
      expect(rows.keys).to eq([ f[:sr], f[:r1], f[:r2], f[:r3], f[:r4], f[:r6], f[:s1], f[:r5] ].map { key(it) })
      # V8-A2: the School Bus route nobody started is Missed (it was Ended by the clock).
      expect(rows.transform_values { it[:status] }.values).to eq(%w[missed missed running on_the_way scheduled cancelled scheduled scheduled])

      expect(rows[key(f[:r3])][:attention]).to eq([ { code: "no_driver", message: "No driver on SG3003C" } ])
      expect(rows[key(f[:r4])][:attention]).to eq([ { code: "no_vehicle", message: "No vehicle assigned" },
                                                    { code: "starts_soon", minutes: 45, message: "Starts in 45 min" } ])
      expect(rows[key(f[:r5])][:attention]).to eq([ { code: "time_changed", minutes: 15, message: "Time changed today (+15 min)" } ])
      expect(rows[key(f[:r1])][:attention]).to eq([])
      expect(rows[key(f[:r1])]).to include(route: "Changi Loop", kind_name: "Corporate Shuttle", site: { id: f[:hq].id, name: "Google Asia Pacific" },
                                           vehicle: { id: f[:bus1].id, plate: "SG1001A", ownership: "own" }, driver: include(name: "Ali"))
      expect(rows[key(f[:sr])]).to include(route: "AM 1", kind_name: "School Route", site: { id: f[:campus].id, name: "SSS campus" })
      expect(rows[key(f[:s1])]).to include(title: "Main Co for Google", route: "Main Co for Google")

      expect(data[:kpis]).to eq(trips_today: 7, running_now: 1, next_2_hours: 3, needs_attention: 3, ended: 0)
      expect(data[:counts]).to eq(all: 8, attention: 3, running: 2, not_started: 3, ended: 3)
      expect(data[:attention].map { it[:key] }).to eq([ f[:r3], f[:r4], f[:r5] ].map { key(it) })
    end

    it "offers filters from today's runs and narrows KPIs, rows and the map; tabs pick the rows" do
      data = board(view)
      expect(data[:filters][:kinds]).to include(shown: true, options: [ { value: "corporate_shuttle", label: "Corporate Shuttle", on: false },
                                                                        { value: "ad_hoc", label: "Ad Hoc / Charter", on: false },
                                                                        { value: "school_route", label: "School Route", on: false } ].sort_by { it[:label] })
      expect(data[:filters][:vehicle_ids][:options].map { it[:label] }).to eq([ "No vehicle", "SG1001A", "SG2002B", "SG3003C" ])
      expect(data[:filters][:site_ids][:options].map { it[:label] }).to eq([ "Google Asia Pacific", "SSS campus" ])
      expect(data).to include(filters_on: 0, filters_available: true)

      data = board(view, vehicle_ids: [ "none" ])
      expect(data[:rows].map { it[:key] }).to eq([ key(f[:r4]) ])
      expect(data[:kpis]).to include(trips_today: 1, needs_attention: 1)
      expect(data[:filters][:vehicle_ids][:options].find { it[:value] == "none" }[:on]).to be(true)
      expect(data[:filters_on]).to eq(1)

      data = board(view, kinds: [ "school_route", "ad_hoc" ], tab: "not_started")
      expect(data[:rows].map { it[:key] }).to eq([ key(f[:s1]) ])
      expect(data[:counts]).to include(all: 2, not_started: 1, ended: 1)

      data = board(view, site_ids: [ f[:hq].id ], tab: "attention")
      expect(data[:rows].map { it[:key] }).to eq([ f[:r3], f[:r4], f[:r5] ].map { key(it) })
    end

    it "draws route lines and buses: GPS when fresh, else by the timetable" do
      map = board(view)[:map]
      expect(map[:lines].map { it[:key] }).not_to include(key(f[:r6]))
      expect(map[:lines].find { it[:key] == key(f[:r1]) }[:points]).to eq([ [ 1.334, 103.962 ], [ 1.276, 103.799 ] ])
      buses = map[:buses].index_by { it[:key] }
      expect(buses.keys).to contain_exactly(key(f[:r2]), key(f[:r3]))
      expect(buses[key(f[:r2])]).to include(lat: 1.30, lng: 103.85, source: "gps", device_status: "moving", heading: 90, plate: "SG2002B", driver_name: "Ben")
      expect(buses[key(f[:r3])]).to include(lat: 1.334, lng: 103.962, source: "timetable", plate: "SG3003C", driver_name: nil)

      expect(buses[key(f[:r2])]).to include(location_off: nil, off_shift_since: nil)

      # V6-B2: the bus's ring follows Ben's Driver app report (a phone): silent 3 minutes with a push token = Location Off (app)
      account = DriverAccount.for_phone!("+6591110002").tap(&:link_memberships!)
      jwt = account.jwts.create!(jti: "spec-ben", exp: 1.day.from_now)
      DriverDevice.create!(driver_jwt: jwt, driver_account: account, platform: "ios", push_token: "t-ben")
      travel_to now + 3.minutes
      bus = board(view)[:map][:buses].find { it[:key] == key(f[:r2]) }
      expect(bus).to include(source: "gps", device_status: "location_off", location_off: { reason: "app", since: (now - 30.seconds).as_json }, heading: nil)

      travel_to now + 15.minutes # GPS 15 min old = not used; 08:30–10:00 at 09:15 = half way
      bus = board(view)[:map][:buses].find { it[:key] == key(f[:r2]) }
      expect(bus).to include(source: "timetable", lat: 1.305, lng: 103.8805)
    end

    it "opens the trip drawer for a run of the view only" do
      get run_api_v1_live_view_path(view[:id], key(f[:r2]))
      expect(response).to have_http_status(:ok), json.inspect
      expect(json[:data]).to include(title: "Google Changi", status: "running", pax: 12, client: { id: f[:google].id, name: "Google" },
                                     vehicle: include(plate: "SG2002B"), driver: include(name: "Ben", phone: "+6591110002"),
                                     when: { started_minutes_ago: 35 }, position: include(source: "gps"))
      expect(json.dig(:data, :stops)).to eq([ { number: 1, name: "Changi Business Park", address: "1 Changi Business Park", time: "08:30", lat: 1.334, lng: 103.962 },
                                              { number: 2, name: "Google Pasir Panjang", address: nil, time: "10:00", lat: 1.276, lng: 103.799 } ])

      get run_api_v1_live_view_path(view[:id], key(f[:sr]))
      expect(json.dig(:data, :stops).map { it[:name] }).to eq([ "Blk 101 Bedok North", "St. Stephen's School" ])
      get run_api_v1_live_view_path(view[:id], key(f[:r4]))
      expect(json.dig(:data, :when)).to eq(starts_in_minutes: 45)

      other = within_tenant(company) { TripOccurrence.find_by!(trip_label: "TID1", client: f[:other]) }
      get run_api_v1_live_view_path(view[:id], key(other))
      expect(response).to have_http_status(:not_found)
    end
  end
end
