require "rails_helper"

# V9-R2: a trip with two versions. Every screen of a run reads that run's own version, every screen of the trip the one in
# force today (or on the asked date); nothing an earlier run shows changes with an edit.
RSpec.describe "Trip revisions" do
  let(:company) { create(:company) }
  let(:user) { create(:user, :admin, company:) }

  describe "a charter whose stops, time, notes and price change on Wednesday" do
    let!(:f) do
      travel_to Time.zone.local(2026, 11, 2, 6, 0) # Monday
      within_tenant(company) do
        bus = create(:vehicle, plate: "PD3318K", seats: 23)
        bus.driver_schedules.create!(driver: create(:driver, name: "Kumar", phone: "+6591234567"), starts_on: Date.new(2026, 10, 1))
        trip = Trips::Save.call(trip: Trip.new, user:, attributes: {
          kind: "ad_hoc", client: create(:client, name: "Google"), title: "Office Bus", starts_on: "2026-11-02", days: [ 1, 2, 3, 4, 5 ], end_mode: "never",
          start_time: "08:00", end_time: "09:00", price: 100, notes: "Old gate",
          stops_attributes: [ { position: 0, name: "Bishan MRT", use: "pu", lat: 1.35, lng: 103.84 }, { position: 1, name: "Old Campus", use: "do", lat: 1.27, lng: 103.79 } ],
          vehicle_requirements_attributes: [ { vehicle_type_id: create(:vehicle_type).id, count: 1 } ], vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: bus.id } ]
        }).trip
        last = trip.stops.last.line_id
        Trips::SaveFrom.call(trip:, user:, from: Date.new(2026, 11, 4), attributes: {
          start_time: "07:30", notes: "New gate", price: 120,
          stops_attributes: [ { id: last, position: 2 }, { position: 1, name: "New Campus", use: "both", lat: 1.29, lng: 103.8 } ]
        })
        { trip:, bus:, last: }
      end
    end

    def run_on(date) = within_tenant(company) { TripOccurrence.find_by!(trip_id: f[:trip].id, date:) }

    def old_day = "2026-11-03"
    def new_day = "2026-11-04"
    def route = { old_day => [ "Bishan MRT", "Old Campus" ], new_day => [ "Bishan MRT", "New Campus", "Old Campus" ] }

    it "shows each run its own version in Convoy OS" do
      sign_in_as(user)
      get api_v1_occurrences_path, params: { from: old_day, to: new_day }
      expect(json[:data].map { [ it[:date], it[:start_time], it[:price].to_f, it[:route_stops].pluck(:name) ] })
        .to eq([ [ old_day, "08:00", 100.0, route[old_day] ], [ new_day, "07:30", 120.0, route[new_day] ] ])

      { old_day => [ "08:00", "Old gate" ], new_day => [ "07:30", "New gate" ] }.each do |date, (time, notes)|
        get api_v1_occurrence_path(run_on(date).id)
        expect(json.dig(:data, :trip)).to include(start_time: time, notes:)
        expect(json.dig(:data, :trip, :stops).pluck(:name)).to eq(route[date])
        get list_api_v1_occurrences_path, params: { from: date, to: date, q: "New Campus" }
        expect(json[:data].size).to eq(date == new_day ? 1 : 0)
        get trip_search_api_v1_scheduler_path, params: { q: "New Campus", date: }
        expect(json.dig(:data, :day).pluck(:date)).to eq(date == new_day ? [ new_day ] : [])
      end
    end

    it "gives the trip as it is now, or on a date, with the same stop ids" do
      sign_in_as(user)
      get api_v1_trip_path(f[:trip].id)
      expect(json[:data]).to include(start_time: "08:00", version: { from: "2026-11-02", until: old_day, one_day: false, changes_on: new_day })
      first = json.dig(:data, :stops).pluck(:id)
      get api_v1_trip_path(f[:trip].id), params: { date: new_day }
      expect(json[:data]).to include(start_time: "07:30", version: { from: new_day, until: nil, one_day: false, changes_on: nil })
      expect(json.dig(:data, :stops).pluck(:id).values_at(0, 2)).to eq(first)
      get prices_api_v1_trip_path(f[:trip].id), params: { date: new_day }
      expect(json.dig(:meta, :total).to_f).to eq(120.0)
      get api_v1_trips_path
      expect(json[:data].sole).to include(start_time: "08:00", route_text: "Bishan MRT to Old Campus")

      travel_to Time.zone.local(2026, 11, 5, 6, 0)
      sign_in_as(user)
      get api_v1_trip_path(f[:trip].id)
      expect(json[:data]).to include(start_time: "07:30", notes: "New gate")
    end

    it "edits from today on when no date is sent: the runs before keep what they were" do
      travel_to Time.zone.local(2026, 11, 5, 6, 0)
      sign_in_as(user)
      get api_v1_trip_path(f[:trip].id)
      patch api_v1_trip_path(f[:trip].id), params: { trip: { notes: "Third gate", lock_version: json.dig(:data, :lock_version) } }, as: :json
      expect(json[:data]).to include(notes: "Third gate")
      expect(within_tenant(company) { [ old_day, new_day, "2026-11-05" ].map { run_on(it).trip.notes } }).to eq([ "Old gate", "New gate", "Third gate" ])
      patch api_v1_trip_path(f[:trip].id), params: { trip: { notes: "Fourth", lock_version: 0 } }, as: :json
      expect(response).to have_http_status(:conflict)
    end

    it "shows the driver, Trip History and the live screens the run's own stops" do
      token = driver_token("91234567")
      { old_day => "Old gate", new_day => "New gate" }.each do |date, notes|
        get api_v1_driver_app_run_path(run_on(date).id), headers: as(token)
        expect(json[:data]).to include(notes:)
        expect(json.dig(:data, :points).pluck(:name)).to eq(route[date])
      end

      travel_to Time.zone.local(2026, 11, 4, 12, 0)
      within_tenant(company) { TripOccurrence.where(trip_id: f[:trip].id, date: ..Date.new(2026, 11, 4)).update_all("status = 'completed', completed_via = 'driver', started_at = starts_at, ended_at = ends_at") }
      sign_in_as(user)
      route.each do |date, names|
        get api_v1_trip_history_run_path(run_on(date).id)
        expect(json.dig(:data, :stops).pluck(:name)).to eq(names)
        expect(json.dig(:data, :trip_info, :notes)).to eq(date == old_day ? "Old gate" : "New gate")
      end
    end

    it "reads the grid of a week with versions in as many queries as without" do
      sign_in_as(user)
      count = lambda do
        seen = 0
        sub = ActiveSupport::Notifications.subscribe("sql.active_record") { |*, p| seen += 1 unless p[:name] == "SCHEMA" || p[:cached] }
        get api_v1_occurrences_path, params: { from: "2026-11-02", to: "2026-11-06" }
        ActiveSupport::Notifications.unsubscribe(sub)
        seen
      end
      count.call
      two = count.call
      within_tenant(company) { Trips::SaveFrom.call(trip: f[:trip], user:, from: Date.new(2026, 11, 5), attributes: { notes: "Third" }) }
      expect(count.call).to eq(two)
    end
  end

  describe "a shuttle that gets an earlier timing on Wednesday and another way on Thursday only" do
    let!(:f) do
      travel_to Time.zone.local(2026, 11, 2, 5, 0)
      within_tenant(company) do
        client = create(:client, name: "Google", live_domains: %w[google.com])
        bus = create(:vehicle, plate: "PC8841T")
        trip = Trips::Save.call(trip: Trip.new, user:, attributes: {
          kind: "corporate_shuttle", client:, route_label: "F", starts_on: "2026-11-02", days: [ 1, 2, 3, 4, 5 ], end_mode: "never", vehicles_count: 1,
          stops_attributes: [ { position: 0, name: "Labrador", use: "pu" }, { position: 1, name: "Alexandra", use: "both" }, { position: 2, name: "MBC", use: "do" } ],
          vehicle_requirements_attributes: [ { vehicle_type_id: create(:vehicle_type).id, count: 1 } ],
          runs_attributes: [ { direction: 1, position: 0, times: %w[08:00 08:10 08:25], slots_attributes: [ { slot_no: 1, vehicle_id: bus.id } ] } ]
        }).trip
        eight = trip.runs.sole.line_id
        alexandra = trip.stops.second.line_id
        Trips::SaveFrom.call(trip:, user:, from: Date.new(2026, 11, 4), attributes: {
          runs_attributes: [ { id: eight, position: 1 }, { direction: 1, position: 0, times: %w[07:00 07:10 07:25] } ]
        })
        Trips::SaveFrom.call(trip:, user:, from: Date.new(2026, 11, 5), one_day: true, attributes: {
          stops_attributes: [ { id: alexandra, name: "Alexandra (Gate 3)" } ],
          runs_attributes: [ { id: eight, times: %w[08:15 08:25 08:40] } ]
        })
        { client:, trip:, eight:, alexandra: }
      end
    end

    def rider
      @rider ||= begin
        account, token = app_user(mobile: "9188 2045")
        app_add_identity(token, kind: "email", value: "rachel@google.com", tag: "work")
        link = ActsAsTenant.without_tenant { ClientRider.find_by!(app_account_id: account.id, company_id: company.id) }
        post "/api/v1/app/organisations/shuttle/#{link.id}/accept", headers: app_as(token), as: :json
        { h: app_as(token), base: "/api/v1/app/shuttles/#{link.id}", account: }
      end
    end

    def day(date)
      get "#{rider[:base]}/routes/#{f[:trip].id}", params: { date: }, headers: rider[:h]
      expect(response).to have_http_status(:ok), json.inspect
      json[:data]
    end

    it "keeps the rider's usual timing and stop over every version" do
      put "#{rider[:base]}/usual", params: { trip_id: f[:trip].id, run_id: f[:eight], stop_id: f[:alexandra] }, headers: rider[:h], as: :json
      expect(response).to have_http_status(:ok), json.inspect

      days = %w[2026-11-03 2026-11-04 2026-11-05 2026-11-06].to_h { [ it, day(it) ] }
      expect(days.transform_values { |d| d[:timings].pluck(:time) }).to eq("2026-11-03" => %w[08:00], "2026-11-04" => %w[07:00 08:00], "2026-11-05" => %w[07:00 08:15], "2026-11-06" => %w[07:00 08:00])
      expect(days.values.map { |d| d[:timings].find { it[:usual] }[:run_id] }.uniq).to eq([ f[:eight] ])

      get "#{rider[:base]}/routes/#{f[:trip].id}", params: { date: "2026-11-05", run_id: f[:eight] }, headers: rider[:h]
      expect(json.dig(:data, :timing, :stops).map { it.slice(:name, :planned_time, :my_stop) }[1]).to eq(name: "Alexandra (Gate 3)", planned_time: "08:25", my_stop: true)
      get "#{rider[:base]}/routes/#{f[:trip].id}/schedule", params: { date: "2026-11-04" }, headers: rider[:h]
      expect(json.dig(:data, :timetable, :timings).pluck(:times)).to eq([ %w[07:00 07:10 07:25], %w[08:00 08:10 08:25] ])
      get "/api/v1/app/home", headers: rider[:h]
      expect(response).to have_http_status(:ok)
      get "/api/v1/app/activity", headers: rider[:h]
      expect(response).to have_http_status(:ok)
      expect { ConvoyApp::Shuttles::Alerts.call }.not_to raise_error

      get rider[:base].delete_suffix("/#{rider[:base].split('/').last}"), headers: rider[:h]
      expect(response).to have_http_status(:ok)
    end

    it "tells the rider their usual timing was taken off for good" do
      put "#{rider[:base]}/usual", params: { trip_id: f[:trip].id, run_id: f[:eight], stop_id: f[:alexandra] }, headers: rider[:h], as: :json
      within_tenant(company) { Trips::SaveFrom.call(trip: f[:trip], user:, from: Date.new(2026, 11, 9), attributes: { runs_attributes: [ { id: f[:eight], _destroy: true } ] }) }
      travel_to Time.zone.local(2026, 11, 9, 5, 0)
      @rider = nil
      get "/api/v1/app/home", headers: rider[:h]
      expect(json.dig(:data, :up_next).pluck(:title)).to include("Pick your usual shuttle")
      expect(day("2026-11-10")[:timings].pluck(:time)).to eq(%w[07:00])
    end
  end
end
