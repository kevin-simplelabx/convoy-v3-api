require "rails_helper"

# Convoy Driver app › dry runs (V4-D2): the run's dry_run block (no passengers), the briefing, a photo and a note / missed
# photo per stop (retake replaces, a photo clears the miss), Send to the Office (complete: false until what the phone counted has
# arrived), late items after done, and that only the run's own driver can send results. Today is Monday 02/11/2026 06:00.
RSpec.describe "Driver app dry runs" do
  let(:company) do
    travel_to Time.zone.local(2026, 11, 2, 7, 30) # before the trips below are made
    create(:company, name: "SimpleDrive")
  end
  let!(:f) do
    within_tenant(company) do
      eric = create(:driver, name: "Eric", phone: "+6591234567")
      other = create(:driver, name: "Tony", phone: "+6598765432")
      bus = create(:vehicle, plate: "PD997M")
      VehicleDriverSchedule.create!(vehicle: bus, driver: eric, starts_on: Date.new(2026, 10, 1))
      type = create(:vehicle_type)
      admin = create(:user, :admin, company:)
      source = Trips::Save.call(trip: Trip.new, user: admin, attributes: {
        kind: "ad_hoc", client_id: create(:client, name: "Google").id, title: "MBC Charter", starts_on: "2026-11-04", start_time: "08:00", end_time: "09:00",
        pax: 20, price: 300, trip_value: 40, days: [],
        stops_attributes: [ { position: 0, name: "Labrador Park MRT", use: "pu", lat: 1.2722, lng: 103.8026, scheduled_time: "08:00" },
                            { position: 1, name: "Alexandra Road", use: "both", lat: 1.2779, lng: 103.8009, scheduled_time: "08:20" },
                            { position: 2, name: "Mapletree Business City", use: "do", lat: 1.2747, lng: 103.7993, scheduled_time: "09:00" } ],
        vehicle_requirements_attributes: [ { vehicle_type_id: type.id, count: 1 } ], vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: bus.id } ]
      }).trip
      dry = Trips::CreateDryRun.call(source: Trip.includes(Trip.shape(:stops, :vehicle_requirements, { runs: :times })).find(source.id), user: admin,
                                     params: { date: "2026-11-02", start_time: "08:00", vehicle_id: bus.id, goal: "learn", photo_mode: "all",
                                               due_at: "2026-11-03T18:00:00+08:00", note: "Take your time" })
      { eric:, other:, bus:, dry:, occ: TripOccurrence.find_by!(trip_id: dry.id) }
    end
  end
  let(:occ) { f[:occ] }
  let(:token) { driver_token("91234567") }
  let(:stops) { within_tenant(company) { occ.trip.stops.order(:position).to_a } }


  def photo(name = "photo.png") = fixture_file_upload(name, "image/png")
  def path(action, **opts) = public_send(:"#{action}_api_v1_driver_app_run_path", occ.id, **opts)
  def drive(action, **params) = post(public_send(:"#{action}_api_v1_driver_app_run_path", occ.id), params: { client_id: SecureRandom.uuid, **params }, headers: as(token), as: :json)
  def send_photo(stop, taken_at: Time.current, **opts)
    post path(:dry_photo), params: { stop_id: stop.line_id, taken_at: taken_at.iso8601, photo: photo, **opts }, headers: as(token)
  end

  def put_stop(stop, **params) = put(path(:dry_stop, stop_id: stop.line_id), params:, headers: as(token), as: :json)
  def dry = within_tenant(company) { f[:dry].reload.dry_run }

  it "shows kind dry_run with the dry_run block and no passengers on the list and in Trip Details" do
    get api_v1_driver_app_runs_path(date: "2026-11-02"), headers: as(token)
    card = json[:data].first
    expect(card).to include(kind: "dry_run", kind_label: "Dry Run", expected_pax: 0, requires: nil)
    expect(card[:dry_run]).to include(goal: "learn", asked_stop_ids: stops.map(&:line_id), note: "Take your time", briefed_at: nil, done_at: nil)
    expect(Time.zone.parse(card[:dry_run][:due_at])).to eq(Time.zone.parse("2026-11-03T18:00:00+08:00"))

    get api_v1_driver_app_run_path(occ.id), headers: as(token)
    expect(json[:data][:passengers]).to eq([])
    expect(json[:data][:dry_run_stops].map { it.slice(:stop_id, :asked, :photo, :note, :miss) }.first).to eq(stop_id: stops.first.line_id, asked: true, photo: nil, note: nil, miss: nil)
  end

  it "runs the whole flow: briefed once, photos, a note, a missed photo, done (complete: false until everything arrived)" do
    post path(:dry_briefed), headers: as(token), as: :json
    expect(response).to have_http_status(:ok), json.inspect
    first = json.dig(:data, :briefed_at)
    expect(first).to be_present
    travel 5.minutes
    post path(:dry_briefed), headers: as(token), as: :json
    expect(json.dig(:data, :briefed_at)).to eq(first)
    expect(dry.driver_id).to eq(f[:eric].id)

    drive(:start)
    send_photo(stops[0])
    expect(response).to have_http_status(:ok), json.inspect
    put_stop(stops[0], note: "  Wait at the taxi stand  ")
    expect(json[:data]).to include(notes: { expected: 0, received: 1 })
    put_stop(stops[1], miss: "nosafe")
    expect(response).to have_http_status(:ok), json.inspect
    expect(within_tenant(company) { dry.stop_results.find_by(trip_stop_id: stops[1].line_id).miss_reason }).to eq("nosafe")

    # the phone counted 2 photos and 1 note: only 1 photo has arrived
    drive(:dry_done, done_at: Time.current.iso8601, photos_expected: 2, notes_expected: 1)
    expect(response).to have_http_status(:ok), json.inspect
    expect(json[:data]).to include(complete: false, photos: { expected: 2, received: 1 }, notes: { expected: 1, received: 1 })
    occ.reload
    expect(occ.ended_at).to be_present
    expect(occ.driver_end).to eq("completed")
    expect(dry.done_at).to be_present
    expect(dry.results_updated_at).to be_nil

    # the photo arrives later: merged, the office sees it changed; the miss is cleared by the photo
    send_photo(stops[1])
    drive(:dry_done, done_at: Time.current.iso8601, photos_expected: 2, notes_expected: 1)
    expect(json[:data]).to include(complete: true)
    expect(dry.results_updated_at).to be_present
    expect(within_tenant(company) { dry.stop_results.find_by(trip_stop_id: stops[1].line_id) }).to be_nil

    get api_v1_driver_app_run_path(occ.id), headers: as(token)
    rows = json[:data][:dry_run_stops]
    expect(rows[0]).to include(note: "Wait at the taxi stand", miss: nil)
    expect(rows[0][:photo]).to include(url: a_string_starting_with("/api/v1/downloads/"), content_type: "image/png")
    expect(rows[1][:photo]).to be_present
    expect(json[:data][:dry_run]).to include(done_at: be_present)
  end

  it "replaces the stop's photo on a retake and ignores an older upload sent again" do
    send_photo(stops[0], taken_at: 2.minutes.ago)
    send_photo(stops[0], taken_at: 1.minute.ago)
    within_tenant(company) do
      expect(dry.photos.count).to eq(1)
      kept = dry.photos.first.taken_at
      send_photo(stops[0], taken_at: 5.minutes.ago)
      expect(dry.photos.reload.first.taken_at).to eq(kept)
    end
  end

  it "keeps a note arriving after done, and an empty note clears it" do
    drive(:start)
    drive(:dry_done, done_at: Time.current.iso8601)
    expect(json[:data]).to include(complete: true)
    expect(dry.results_updated_at).to be_nil

    put_stop(stops[2], note: "Gate code 4471")
    expect(response).to have_http_status(:ok)
    first = dry.results_updated_at
    expect(first).to be_present
    put_stop(stops[2], note: "")
    expect(within_tenant(company) { dry.stop_results.count }).to eq(0)
  end

  it "refuses a bad miss reason, a stop of another trip and a call with nothing to save" do
    put_stop(stops[0], miss: "tired")
    expect(response).to have_http_status(:unprocessable_content)
    put_stop(stops[0])
    expect(response).to have_http_status(:unprocessable_content)
    put path(:dry_stop, stop_id: 0), params: { note: "x" }, headers: as(token), as: :json
    expect(response).to have_http_status(:unprocessable_content)
    post path(:dry_photo), params: { stop_id: stops[0].line_id }, headers: as(token)
    expect(response).to have_http_status(:unprocessable_content)
  end

  it "needs the run to be started before done" do
    drive(:dry_done)
    expect(json.dig(:error, :code)).to eq("not_started")
    expect(dry.done_at).to be_nil
  end

  it "is for the run's own driver only" do
    other = driver_token("98765432")
    post path(:dry_briefed), headers: as(other), as: :json
    expect(response).to have_http_status(:not_found)
    post path(:dry_photo), params: { stop_id: stops[0].line_id, photo: photo }, headers: as(other)
    expect(response).to have_http_status(:not_found)
    put path(:dry_stop, stop_id: stops[0].line_id), params: { note: "x" }, headers: as(other), as: :json
    expect(response).to have_http_status(:not_found)
    expect(within_tenant(company) { [ dry.briefed_at, dry.photos.count, dry.stop_results.count ] }).to eq([ nil, 0, 0 ])
  end

  it "refuses a trip that is not a dry run" do
    within_tenant(company) do
      src = f[:dry].dry_run.source_trip
      src_occ = TripOccurrence.where(trip_id: src.id).first
      expect { DriverApp::DryRun.call(account: nil, member: f[:eric], occ: src_occ, action: "briefed", params: {}) }
        .to raise_error(ApplicationService::Error, /not a dry run/)
    end
  end
end
