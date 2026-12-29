require "rails_helper"

# V4-D1: Dry Run trips. Create Dry Run from a Scheduler trip (stops, pins and times copied, photos asked where the trip
# has none), New Trip > Dry Run (no client needed), the run on the Scheduler with its dry_run block, and the database
# rule that only a dry run may have no client. Today is Monday 02/11/2026 06:00.
RSpec.describe "Dry runs (V4-D1)" do
  let(:company) { create(:company) }
  let!(:f) do
    within_tenant(company) do
      hup = create(:operator, name: "Hup Seng")
      ext = create(:operator, :external, name: "Far Away Coaches")
      own = create(:vehicle, plate: "PD997M")
      driver = create(:driver, name: "Eric Pang")
      VehicleDriverSchedule.create!(vehicle: own, driver:, starts_on: Date.new(2026, 10, 1))
      type = create(:vehicle_type)
      client = create(:client, name: "Google")
      admin = create(:user, :admin, company:)
      source = Trips::Save.call(trip: Trip.new, user: admin, attributes: {
        kind: "ad_hoc", client_id: client.id, title: "MBC Charter", starts_on: "2026-11-04", start_time: "08:00", end_time: "09:00",
        pax: 20, price: 300, trip_value: 40, days: [], notes: "Client notes stay on the trip",
        stops_attributes: [
          { position: 0, name: "Labrador Park MRT", use: "pu", lat: 1.2722, lng: 103.8026, address: "Exit A", driver_note: "Wait at the taxi stand",
            street_view_url: "https://maps.google.com/sv1", scheduled_time: "08:00", vias: [ { lat: 1.2750, lng: 103.8020 } ] },
          { position: 1, name: "Alexandra Road", use: "both", lat: 1.2779, lng: 103.8009, scheduled_time: "08:20" },
          { position: 2, name: "Mapletree Business City", use: "do", lat: 1.2747, lng: 103.7993, scheduled_time: "09:00" }
        ],
        vehicle_requirements_attributes: [ { vehicle_type_id: type.id, count: 1 } ],
        vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: own.id } ]
      }).trip
      labrador = source.stops.find { it.name == "Labrador Park MRT" }
      labrador.photos.create!(company_id: company.id, position: 0, photo: Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/photo.png"), "image/png"))
      { own:, driver:, type:, client:, admin:, source:, labrador:,
        managed: create(:vehicle, plate: "PC7475L", operator: hup), external: create(:vehicle, plate: "XA1234B", operator: ext) }
    end
  end

  before do
    travel_to Time.zone.local(2026, 11, 2, 6, 0)
    sign_in_as(f[:admin])
  end

  def create_dry_run(trip = f[:source], **params)
    post "/api/v1/trips/#{trip.id}/dry_run", params:, as: :json
    json
  end

  describe "POST /trips/:id/dry_run" do
    it "makes a one-off Dry Run trip on the date with the trip's stops, pins and times moved to the new start" do
      create_dry_run(date: "2026-11-05", start_time: "10:30", vehicle_id: f[:own].id, goal: "time", photo_mode: "missing",
                     due_at: "2026-11-06T18:00:00+08:00", note: "Note where to stop safely")
      expect(response).to have_http_status(:created), json.inspect

      data = json[:data]
      expect(data).to include(kind: "dry_run", kind_name: "Dry Run", title: "Dry Run: MBC Charter", client_id: nil, client_name: nil,
                              starts_on: "2026-11-05", days: [], start_time: "10:30", end_time: "11:30", pax: 0, price: "0.0",
                              trip_value: "0.0", operator_cost: nil)
      expect(data[:trip_id]).not_to eq(f[:source].decorate.trip_id)
      expect(data[:stops].map { it.slice(:name, :scheduled_time, :driver_note, :photo_asked) }).to eq([
        { name: "Labrador Park MRT", scheduled_time: "10:30", driver_note: "Wait at the taxi stand", photo_asked: false },
        { name: "Alexandra Road", scheduled_time: "10:50", driver_note: nil, photo_asked: true },
        { name: "Mapletree Business City", scheduled_time: "11:30", driver_note: nil, photo_asked: true }
      ])
      expect(data[:stops].first).to include(street_view_url: "https://maps.google.com/sv1", address: "Exit A", photos: [])
      expect(data[:stops].map { it[:vias] }).to eq([ [ { lat: 1.275, lng: 103.802 } ], [], [] ])
      expect(data[:dry_run]).to include(goal: "time", goal_name: "Record the Times", photo_mode: "missing", note: "Note where to stop safely",
                                        source: { trip_id: f[:source].id, trip_no: f[:source].decorate.trip_id, title: "MBC Charter", discarded: false })
      expect(data[:dry_run][:photo_stops].map { it[:name] }).to eq([ "Alexandra Road", "Mapletree Business City" ])
      expect(data[:notes]).to be_nil

      run = json[:meta][:occurrences].sole
      expect(run).to include(date: "2026-11-05", lock_version: 0)
      within_tenant(company) do
        occ = TripOccurrence.find(run[:id])
        expect(occ).to have_attributes(kind: "dry_run", client_id: nil, price: 0, trip_value: 0, operator_cost: nil, vehicle_id: f[:own].id,
                                       driver_id: f[:driver].id, start_time: 630, end_time: 690)
        dry = TripDryRun.find_by!(trip_id: data[:id])
        expect(dry).to have_attributes(source_trip_id: f[:source].id, created_by_id: f[:admin].id, due_at: Time.zone.local(2026, 11, 6, 18))
        expect(dry.trip.stops.map(&:source_stop_id)).to eq(f[:source].stops.map(&:line_id))
      end
    end

    it "defaults to tomorrow at the trip's time, Learn the Route, photos at stops with none, and no vehicle (Unassigned Trips)" do
      create_dry_run
      expect(response).to have_http_status(:created), json.inspect
      expect(json[:data]).to include(starts_on: "2026-11-03", start_time: "08:00", end_time: "09:00", vehicle_slots: [])
      expect(json[:data][:dry_run]).to include(goal: "learn", photo_mode: "missing", due_at: nil)
      expect(json[:meta][:occurrences].sole).to include(date: "2026-11-03")
    end

    it "asks every stop with Every stop, and none with No photos" do
      expect(create_dry_run(photo_mode: "all")[:data][:stops].pluck(:photo_asked)).to eq([ true, true, true ])
      expect(create_dry_run(photo_mode: "none")[:data][:stops].pluck(:photo_asked)).to eq([ false, false, false ])
    end

    it "takes a managed bus and refuses an external operator's bus, a past date, a dry run, a past deadline and a bad purpose" do
      create_dry_run(vehicle_id: f[:managed].id)
      expect(response).to have_http_status(:created), json.inspect

      create_dry_run(vehicle_id: f[:external].id)
      expect(response).to have_http_status(:unprocessable_content)
      expect(json[:error][:message]).to include("our own bus or a managed bus")

      create_dry_run(date: "2026-11-01")
      expect(json[:error][:message]).to eq("01/11/2026 has passed. Pick today or a later date")

      dry = within_tenant(company) { Trip.dry_run.last }
      create_dry_run(dry)
      expect(json[:error][:message]).to eq("This trip is already a dry run. Make the dry run from the original trip")

      create_dry_run(due_at: "2026-11-01T18:00:00+08:00")
      expect(response).to have_http_status(:unprocessable_content)
      create_dry_run(goal: "fun")
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "copies a shuttle's first run (its times at the stops)" do
      shuttle = within_tenant(company) do
        Trips::Save.call(trip: Trip.new, user: f[:admin], attributes: {
          kind: "corporate_shuttle", client_id: f[:client].id, route_label: "F", starts_on: "2026-11-02", days: [ 1, 2, 3, 4, 5 ], end_mode: "never",
          stops_attributes: [ { position: 0, name: "Labrador", use: "pu" }, { position: 1, name: "MBC", use: "do" } ],
          vehicle_requirements_attributes: [ { vehicle_type_id: f[:type].id, count: 1 } ], price_table: [ { row: "all", col: "all", amount: 50 } ],
          runs_attributes: [ { direction: 1, position: 1, times: %w[17:30 17:55] }, { direction: 1, position: 0, times: %w[07:30 07:50] } ]
        }).trip
      end
      create_dry_run(shuttle, start_time: "09:00")
      expect(response).to have_http_status(:created), json.inspect
      expect(json[:data]).to include(kind: "dry_run", start_time: "09:00", end_time: "09:20")
      expect(json[:data][:stops].pluck(:scheduled_time)).to eq(%w[09:00 09:20])
    end

    it "is undone by deleting the dry run" do
      id = create_dry_run[:data][:id]
      delete "/api/v1/trips/#{id}"
      expect(response).to have_http_status(:no_content)
      within_tenant(company) { expect(TripOccurrence.where(trip_id: id).visible).to be_empty }
    end
  end

  describe "New Trip > Dry Run" do
    def new_dry_run(**attrs)
      post api_v1_trips_path, params: { trip: {
        kind: "dry_run", starts_on: "2026-11-04", start_time: "07:00", end_time: "08:00", price: 99, trip_value: 25, operator_cost: 10, pax: 12,
        stops_attributes: [ { position: 0, name: "New Depot", use: "pu" }, { position: 1, name: "New School", use: "do" }, { position: 2, name: "Bend", use: "via" } ],
        vehicle_requirements_attributes: [ { vehicle_type_id: f[:type].id, count: 1 } ]
      }.merge(attrs) }, as: :json
      json
    end

    it "saves without a client, with no price, pay or passengers, and asks a photo at each new stop (not waypoints)" do
      new_dry_run(dry_run_attributes: { note: "Find the gate" })
      expect(response).to have_http_status(:created), json.inspect
      expect(json[:data]).to include(kind: "dry_run", title: "Dry Run", client_id: nil, price: "0.0", trip_value: "0.0", operator_cost: nil, pax: 0)
      expect(json[:data][:dry_run]).to include(goal: "learn", photo_mode: "missing", note: "Find the gate", source: nil)
      expect(json[:data][:stops].pluck(:photo_asked)).to eq([ true, true, false ])
    end

    it "keeps a client for reference, and refuses repeat days, passengers and turning another trip into a dry run" do
      new_dry_run(client_id: f[:client].id, title: "Learn MBC")
      expect(json[:data]).to include(client_id: f[:client].id, client_name: "Google", title: "Learn MBC")

      new_dry_run(days: [ 1, 2 ], end_mode: "never")
      expect(json[:error][:message]).to include("one-off trip")

      new_dry_run(stops_attributes: [ { position: 0, name: "A", use: "pu", students_attributes: [ { position: 0, name: "Tom" } ] } ])
      expect(json[:error][:message]).to include("no passengers")

      patch "/api/v1/trips/#{f[:source].id}", params: { trip: { kind: "dry_run", lock_version: f[:source].lock_version } }, as: :json
      expect(response).to have_http_status(:unprocessable_content)
      expect(json[:error][:message]).to include("Create a dry run from the trip")
    end

    it "still needs a client on every other kind" do
      post api_v1_trips_path, params: { trip: { kind: "ad_hoc", starts_on: "2026-11-04", start_time: "07:00", end_time: "08:00",
                                                stops_attributes: [ { position: 0, name: "A", use: "pu" }, { position: 1, name: "B", use: "do" } ],
                                                vehicle_requirements_attributes: [ { vehicle_type_id: f[:type].id, count: 1 } ] } }, as: :json
      expect(response).to have_http_status(:unprocessable_content)
      expect(json).to have_error_field("client_id", code: "required", message: "Pick the client this trip is for, at the top of the form")
    end
  end

  describe "Scheduler" do
    it "carries the dry run block on the run, and the drawer" do
      create_dry_run(date: "2026-11-03", vehicle_id: f[:own].id, due_at: "2026-11-04T18:00:00+08:00")
      get "/api/v1/scheduler", params: { from: "2026-11-03" }
      expect(response).to have_http_status(:ok)
      run = json[:data][:occurrences].find { it[:kind] == "dry_run" }
      expect(run).to include(client_id: nil, client_name: nil, price: "0.0", trip_value: "0.0", color: nil)
      expect(run[:dry_run]).to include(goal: "learn", due_at: "2026-11-04T18:00:00.000+08:00",
                                       source: include(trip_id: f[:source].id, title: "MBC Charter"))
      expect(run[:dry_run][:photo_stops].pluck(:name)).to eq([ "Alexandra Road", "Mapletree Business City" ])

      get "/api/v1/occurrences/#{run[:id]}", params: { date: "2026-11-03" }
      expect(json[:data][:dry_run][:goal]).to eq("learn")
      expect(json[:data][:trip][:dry_run][:photo_mode]).to eq("missing")

      get "/api/v1/occurrences/list", params: { from: "2026-11-03", to: "2026-11-03" }
      expect(json[:meta][:kinds]).to include("dry_run")
    end
  end

  describe "Reports" do
    it "never offers a dry run to the Shuttle Report" do
      id = create_dry_run[:data][:id]
      get "/api/v1/reports/shuttle", params: { trip_id: id, period: "m|2026-11" }
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "database rule" do
    it "allows no client only on a dry run (CHECK trips_client_unless_dry_run)" do
      within_tenant(company) do
        expect { Trip.transaction(requires_new: true) { f[:source].update_columns(client_id: nil) } } # rubocop:disable Rails/SkipsModelValidations
          .to raise_error(ActiveRecord::StatementInvalid, /trips_client_unless_dry_run/)
        dry = Trip.dry_run.create!(company:, starts_on: Date.new(2026, 11, 4), start_time: 420, end_time: 480,
                                   stops: [ TripStop.new(position: 0, name: "A", use: "pu") ],
                                   vehicle_requirements: [ TripVehicleRequirement.new(vehicle_type: f[:type], count: 1) ])
        expect(dry.reload).to have_attributes(client_id: nil, kind: "dry_run")
        expect(dry.dry_run).to be_present
      end
    end
  end
end
