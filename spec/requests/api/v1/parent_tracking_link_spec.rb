require "rails_helper"

# V6-D1 School Run Parent Tracking Link: one link per trip × slot, Turn Off, and the public page worked out from the run
# and its live GPS only (never stops, never a guessed position).
RSpec.describe "School Run Parent Tracking Link" do
  let(:company) { create(:company) }
  let(:stubs) { Faraday::Adapter::Test::Stubs.new }
  let(:osrm_calls) { [] }
  let!(:f) do
    within_tenant(company) do
      kumar = create(:driver, name: "Kumar Rajan")
      bus = create(:vehicle, plate: "PD3318K", seats: 13)
      bus.driver_schedules.create!(driver: kumar, starts_on: Date.new(2026, 10, 1))
      { client: create(:client, name: "Eastern Coaches", kind: :transport_company), type: create(:vehicle_type, seats: 13),
        bus:, spare: create(:vehicle, plate: "PC1234A", seats: 40) }
    end
  end

  before do
    ENV["OSRM_URL"] = "http://osrm.test"
    osrm = Roads::Osrm.new
    osrm.instance_variable_set(:@connection, Faraday.new(url: "http://osrm.test") { it.adapter :test, stubs })
    Roads.reset!
    Roads.client = osrm
    stubs.get(%r{/route/v1/driving/}) do |env|
      osrm_calls << env.url.path
      [ 200, {}, { code: "Ok", routes: [ { distance: 5000, duration: 900, geometry: "road_line_#{osrm_calls.size}" } ] }.to_json ]
    end
    travel_to Time.zone.local(2026, 11, 2, 6, 0) # Monday
    sign_in_as(create(:user, company:))
  end

  after do
    ENV.delete("OSRM_URL")
    Roads.reset!
  end

  def create_trip(**attrs)
    post api_v1_trips_path, params: { trip: {
      kind: "school_run", direction: "to_school", client_id: f[:client].id, title: "Red Swastika AM 13", starts_on: "2026-11-02",
      days: [ 1, 2, 3, 4, 5 ], end_mode: "never",
      vehicle_requirements_attributes: [ { vehicle_type_id: f[:type].id, count: 1 } ], vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: f[:bus].id } ],
      stops_attributes: [
        { position: 0, name: "Blk 443A Bedok", use: "pu", scheduled_time: "06:40", lat: 1.3266, lng: 103.937 },
        { position: 1, name: "Blk 120 Bedok", use: "pu", scheduled_time: "06:55", lat: 1.3311, lng: 103.9366 },
        { position: 2, name: "Red Swastika School", use: "do", scheduled_time: "07:15", lat: 1.3305, lng: 103.9418 }
      ]
    }.merge(attrs) }, as: :json
    expect(response).to have_http_status(:created), json.inspect
    json[:data]
  end

  def run_on(trip, date)
    get api_v1_occurrences_path, params: { trip_id: trip[:id], date: }
    json[:data].first
  end

  def share(occ)
    post parent_link_api_v1_occurrence_path(occ[:id]), as: :json
    json[:data]
  end

  def page(token)
    get api_v1_public_tracking_path(token)
    json
  end

  def occurrence(occ) = within_tenant(company) { TripOccurrence.find(occ[:id]) }

  def report(occ, at: Time.current, **attrs)
    within_tenant(company) do
      o = occurrence(occ)
      VehicleLivePosition.create!(vehicle: o.vehicle, lat: 1.3290, lng: 103.9370, heading: 90, speed_kmh: 30, device_status: "moving",
                                  source: "tracker", recorded_at: at, occurrence_id: o.id, occurrence_date: o.date, **attrs)
    end
  end

  describe "sharing" do
    it "gives one link per trip × slot until the trip ends, shown in the drawer, and Turn Off stops it" do
      trip = create_trip(end_mode: "date", ends_on: "2026-12-18")
      occ = run_on(trip, "2026-11-03")
      link = share(occ)
      expect(response).to have_http_status(:created)
      expect(link).to include(valid_until: "2026-12-18", api_path: "/api/v1/public/tracking/#{link[:token]}")

      expect(share(run_on(trip, "2026-11-10"))[:token]).to eq(link[:token])
      get api_v1_occurrence_path(occ[:id])
      expect(json.dig(:data, :parent_link)).to eq(token: link[:token], valid_until: "2026-12-18")

      delete parent_link_api_v1_occurrence_path(occ[:id])
      expect(response).to have_http_status(:no_content)
      get api_v1_occurrence_path(occ[:id])
      expect(json.dig(:data, :parent_link)).to be_nil
      delete api_v1_session_path
      get api_v1_public_tracking_path(link[:token])
      expect(response).to have_http_status(:gone)
      expect(json.dig(:error, :message)).to eq("This link no longer works")
    end

    it "makes a new token after Turn Off, and works a year from sharing when the trip never ends" do
      occ = run_on(create_trip, "2026-11-03")
      first = share(occ)
      expect(first[:valid_until]).to eq("2027-11-02")
      delete parent_link_api_v1_occurrence_path(occ[:id])
      expect(share(occ)[:token]).not_to eq(first[:token])
    end

    it "gives each bus of a School Run its own link" do
      trip = create_trip(vehicles_count: 2, vehicle_requirements_attributes: [ { vehicle_type_id: f[:type].id, count: 2 } ],
                         vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: f[:bus].id }, { slot_no: 2, vehicle_id: f[:spare].id } ])
      get api_v1_occurrences_path, params: { trip_id: trip[:id], date: "2026-11-03" }
      tokens = json[:data].map { share(it)[:token] }
      expect(tokens.uniq.size).to eq(2)
    end

    it "refuses a one-off School Run and other kinds" do
      occ = run_on(create_trip(days: [], end_mode: nil), "2026-11-02")
      post parent_link_api_v1_occurrence_path(occ[:id]), as: :json
      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig(:error, :code)).to eq("not_series")
    end
  end

  describe "public page" do
    let(:trip) { create_trip }
    let(:occ) { run_on(trip, "2026-11-02") }
    let!(:token) { share(occ)[:token] }

    before { delete api_v1_session_path }

    it "shows the next run when no run is on the road, never the stops" do
      data = page(token)[:data]
      expect(data).to include(link_type: "series", state: "idle", company: company.name, title: "Red Swastika AM 13", kind: "School Run",
                              direction: "to_school", next: { date: "2026-11-02", start_time: "06:40", direction: "to_school" }, powered_by: "CONVOY", time_format: "12")
      expect(response.body).not_to include("Bedok")
      expect(data).not_to have_key(:line)
    end

    it "skips cancelled runs and today's run once ended for Next" do
      within_tenant(company) do
        occurrence(occ).update_columns(started_at: Time.current, ended_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
        TripOccurrence.find(run_on_id(trip, "2026-11-03")).update_columns(status: "cancelled") # rubocop:disable Rails/SkipsModelValidations
      end
      expect(page(token).dig(:data, :next)).to include(date: "2026-11-04")
    end

    it "shows the bus on the way from the driver's On the Way, with the road line and live GPS, then running after a stop" do
      within_tenant(company) { occurrence(occ).update_columns(started_at: Time.current) } # rubocop:disable Rails/SkipsModelValidations
      report(occ)
      data = page(token)[:data]
      expect(data).to include(state: "on_the_way", phase: "on_the_way", end_time: "07:15", driver: "Kumar", line: "road_line_1",
                              vehicle: { plate: "PD3318K", seats: 13, picture: "hiace-commuter-hr" })
      expect(data[:position]).to include(lat: 1.329, lng: 103.937)
      expect(response.body).not_to include("Bedok")

      within_tenant(company) do
        o = occurrence(occ)
        o.stop_events.create!(occurrence_date: o.date, position: 0, departed_at: Time.current, source: "driver_app")
      end
      expect(page(token).dig(:data, :state)).to eq("running")
      expect(osrm_calls.size).to eq(1) # the line is kept on the link
    end

    it "shows today's bus when a replacement bus does the run" do
      within_tenant(company) { occurrence(occ).update_columns(started_at: Time.current, vehicle_id: f[:spare].id) } # rubocop:disable Rails/SkipsModelValidations
      expect(page(token).dig(:data, :vehicle, :plate)).to eq("PC1234A")
    end

    it "never shows an old, approximate or other run's position (no_gps)" do
      within_tenant(company) { occurrence(occ).update_columns(started_at: Time.current) } # rubocop:disable Rails/SkipsModelValidations
      expect(page(token)[:data]).to include(state: "no_gps", phase: "on_the_way", position: nil)

      report(occ, at: 11.minutes.ago)
      expect(page(token).dig(:data, :state)).to eq("no_gps")
      within_tenant(company) { VehicleLivePosition.update_all(recorded_at: Time.current, approximate: true) } # rubocop:disable Rails/SkipsModelValidations
      expect(page(token).dig(:data, :state)).to eq("no_gps")
      within_tenant(company) { VehicleLivePosition.update_all(approximate: false, occurrence_id: nil) } # rubocop:disable Rails/SkipsModelValidations
      expect(page(token).dig(:data, :state)).to eq("no_gps")
    end

    it "is not running after Force End" do
      within_tenant(company) { occurrence(occ).update_columns(started_at: Time.current, ended_at: Time.current) } # rubocop:disable Rails/SkipsModelValidations
      expect(page(token).dig(:data, :state)).to eq("idle")
    end

    it "redoes the road line when the stops change, and shows no line when OSRM is down" do
      within_tenant(company) { occurrence(occ).update_columns(started_at: Time.current) } # rubocop:disable Rails/SkipsModelValidations
      expect(page(token).dig(:data, :line)).to eq("road_line_1")
      within_tenant(company) { Trip.find(trip[:id]).stops.find_by(position: 1).update!(lat: 1.335) }
      expect(page(token).dig(:data, :line)).to eq("road_line_2")

      within_tenant(company) { Trip.find(trip[:id]).stops.find_by(position: 1).update!(lat: 1.336) }
      stubs.instance_variable_get(:@stack).clear
      stubs.get(%r{/route/}) { [ 500, {}, "{}" ] }
      expect(page(token).dig(:data, :line)).to be_nil
    end

    it "stops working after the trip's last date and is removed 7 days later" do
      within_tenant(company) { Trip.find(trip[:id]).update_columns(end_mode: "date", ends_on: Date.new(2026, 11, 6)) } # rubocop:disable Rails/SkipsModelValidations
      travel_to Time.zone.local(2026, 11, 7, 6, 0)
      get api_v1_public_tracking_path(token)
      expect(response).to have_http_status(:gone)

      travel_to Time.zone.local(2026, 11, 14, 6, 0)
      within_tenant(company) { TrackingLinks::Purge.call }
      get api_v1_public_tracking_path(token)
      expect(response).to have_http_status(:not_found)
    end
  end

  def run_on_id(trip, date)
    within_tenant(company) { TripOccurrence.find_by!(trip_id: trip[:id], date:).id }
  end
end
