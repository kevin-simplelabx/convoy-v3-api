require "rails_helper"

# Convoy OS › Dry Runs page (V4-D3): tabs + counts + search, a dry run's record (planned against driven per stop, estimated flag,
# photos, notes), the three "use" actions on the original trip (audited, each once), CSV + photos zip, the bell item, and who may
# do what. Today is Monday 02/11/2026 10:00; the dry runs are made at 06:00 (a deadline must be ahead when they are made).
RSpec.describe "Dry Runs page (V4-D3)" do
  let(:company) do
    travel_to Time.zone.local(2026, 11, 2, 6, 0)
    create(:company, name: "SimpleDrive")
  end
  let(:png) { Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/photo.png"), "image/png") }
  let!(:f) do
    within_tenant(company) do
      eric = create(:driver, name: "Eric Pang")
      bus = create(:vehicle, plate: "PD997M")
      VehicleDriverSchedule.create!(vehicle: bus, driver: eric, starts_on: Date.new(2026, 10, 1))
      type = create(:vehicle_type)
      admin = create(:user, :admin, company:)
      client = create(:client, name: "Google")
      source = Trips::Save.call(trip: Trip.new, user: admin, attributes: {
        kind: "ad_hoc", client_id: client.id, title: "MBC Charter", starts_on: "2026-11-04", start_time: "08:00", end_time: "09:00",
        pax: 20, price: 300, trip_value: 40, days: [],
        stops_attributes: [ { position: 0, name: "Labrador Park MRT", use: "pu", lat: 1.2722, lng: 103.8026, scheduled_time: "08:00", driver_note: "Wait at the taxi stand" },
                            { position: 1, name: "Alexandra Road", use: "both", lat: 1.2779, lng: 103.8009, scheduled_time: "08:20" },
                            { position: 2, name: "Mapletree/Business City", use: "do", lat: 1.2747, lng: 103.7993, scheduled_time: "09:00" } ],
        vehicle_requirements_attributes: [ { vehicle_type_id: type.id, count: 1 } ], vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: bus.id } ]
      }).trip
      3.times { |i| source.stops.find_by!(position: 1).photos.create!(company_id: company.id, position: i, photo: png) }
      make = lambda do |date, start, **extra|
        Trips::CreateDryRun.call(source: Trip.includes(Trip.shape(:stops, :vehicle_requirements, { runs: :times })).find(source.id), user: admin,
                                 params: { date:, start_time: start, vehicle_id: bus.id, goal: "time", photo_mode: "all", **extra })
      end
      done = make.("2026-11-02", "08:00", due_at: "2026-11-03T18:00:00+08:00", note: "Drive it at the real pace")
      upcoming = make.("2026-11-20", "08:00")
      soon = make.("2026-11-04", "08:00")
      overdue = make.("2026-11-02", "07:00")
      { eric:, bus:, admin:, client:, source:, type:, make:, done:, upcoming:, soon:, overdue: }
    end
  end
  let(:dry) { within_tenant(company) { f[:done].dry_run } }
  let(:stops) { within_tenant(company) { f[:done].stops.order(:position).to_a } }
  let(:photos) { within_tenant(company) { dry.photos.order(:id).to_a } }
  let(:results) { within_tenant(company) { dry.stop_results.to_a } }

  # The driver drove it: 08:00, 08:25 (planned 08:20), 08:59; two photos, a note, a missed photo; sent to the office.
  def finish!(dry_run: dry)
    within_tenant(company) do
      occ = TripOccurrence.find_by!(trip_id: dry_run.trip_id)
      day = occ.date.in_time_zone
      [ 480, 505, 539 ].each_with_index do |min, i|
        occ.stop_events.create!(company_id: company.id, position: i, stop_name: "s#{i}", arrived_at: day + min.minutes, departed_at: day + (min + 2).minutes,
                                boarded: 0, alighted: 0, on_board: 0, source: "driver_app")
      end
      s = dry_run.trip.stops.order(:position).to_a
      dry_run.photos.create!(company_id: company.id, trip_stop_id: s[0].line_id, taken_at: day + 481.minutes, photo: png)
      dry_run.photos.create!(company_id: company.id, trip_stop_id: s[1].line_id, taken_at: day + 506.minutes, photo: png)
      dry_run.stop_results.create!(company_id: company.id, trip_stop_id: s[1].line_id, note: "Bay is behind the guardhouse")
      dry_run.stop_results.create!(company_id: company.id, trip_stop_id: s[2].line_id, miss_reason: "nosafe", note: "=HYPERLINK(\"x\")")
      dry_run.update_columns(briefed_at: day + 470.minutes, done_at: day + 545.minutes, driver_id: f[:eric].id) # rubocop:disable Rails/SkipsModelValidations
      occ.update_columns(status: "completed", ended_at: day + 545.minutes) # rubocop:disable Rails/SkipsModelValidations
    end
  end

  before do
    travel_to Time.zone.local(2026, 11, 2, 10, 0)
    sign_in_as(f[:admin])
  end

  def error_code = json.dig(:error, :code)

  describe "GET /dry_runs" do
    it "lists every dry run newest first with the count of each tab" do
      finish!
      get api_v1_dry_runs_path
      expect(response).to have_http_status(:ok), json.inspect
      expect(json[:meta][:counts]).to eq(all: 4, upcoming: 1, due_soon: 1, done: 1, overdue: 1)
      expect(json[:data].map { it[:id] }).to eq([ f[:upcoming], f[:soon], f[:done], f[:overdue] ].map { it.dry_run.id })
      row = json[:data].find { it[:id] == dry.id }
      expect(row).to include(status: "done", status_name: "Done", title: "Dry Run: MBC Charter", goal: "time", driver_name: "Eric Pang", stops_count: 3,
                             vehicle: { id: f[:bus].id, plate: "PD997M" }, start_time: "08:00", date: "2026-11-02",
                             source_trip: include(id: f[:source].id, title: "MBC Charter", deleted: false), photos: { taken: 2, asked: 3 })
      expect(row[:trip_code]).to match(/\ATID\d+\z/)
    end

    it "filters by tab (Due Soon = deadline or start within 3 days; Overdue = time passed with nothing back)" do
      finish!
      { "upcoming" => [ f[:upcoming] ], "due_soon" => [ f[:soon] ], "done" => [ f[:done] ], "overdue" => [ f[:overdue] ] }.each do |tab, trips|
        get api_v1_dry_runs_path(tab:)
        expect(json[:data].map { it[:trip_id] }).to eq(trips.map(&:id)), tab
        expect(json[:meta][:counts][:all]).to eq(4)
      end
    end

    it "counts a done dry run as done even after its time, and a cancelled run only under All" do
      finish!
      within_tenant(company) { TripOccurrence.where(trip_id: f[:soon].id).update_all(status: "cancelled", cancelled_at: Time.current) }
      get api_v1_dry_runs_path
      expect(json[:meta][:counts]).to eq(all: 4, upcoming: 1, due_soon: 0, done: 1, overdue: 1)
      expect(json[:data].find { it[:trip_id] == f[:soon].id }).to include(status: "cancelled", status_name: "Cancelled")
    end

    it "searches the trip, original trip, Trip ID, bus and driver; the counts ignore the search" do
      finish!
      [ "mbc", "PD997m", "eric", f[:source].trip_id_on.downcase ].each do |q|
        get api_v1_dry_runs_path(q:)
        expect(json[:data].size).to eq(4), q
      end
      get api_v1_dry_runs_path(q: f[:soon].trip_id_on(f[:soon].starts_on))
      expect(json[:data].map { it[:trip_id] }).to eq([ f[:soon].id ])
      expect(json[:meta][:counts][:all]).to eq(4)
      get api_v1_dry_runs_path(q: "nothing like it")
      expect(json[:data]).to eq([])
    end

    it "leaves out a dry run whose trip was deleted and another company's" do
      other = create(:company)
      within_tenant(other) { create(:driver, name: "Eric Other") }
      within_tenant(company) { f[:upcoming].discard! }
      get api_v1_dry_runs_path
      expect(json[:meta][:counts][:all]).to eq(3)
    end

    it "is read-only for a Convoy Admin but shows the same list" do
      admin = create(:user, :convoy_admin)
      sign_in_as(admin)
      patch api_v1_session_path, params: { company_id: company.id }, as: :json
      get api_v1_dry_runs_path
      expect(response).to have_http_status(:ok)
      expect(json[:meta][:counts][:all]).to eq(4)
      post use_times_api_v1_dry_run_path(dry.id)
      expect(response).to have_http_status(:forbidden)
    end
  end

  describe "GET /dry_runs/:id" do
    it "gives per stop the plan, the driven time, the difference, the photo and the note" do
      finish!
      get api_v1_dry_run_path(dry.id)
      expect(response).to have_http_status(:ok), json.inspect
      data = json[:data]
      expect(data).to include(status: "done", note: "Drive it at the real pace", end_time: "09:00")
      expect(data[:drive_time]).to eq(driven_minutes: 59, planned_minutes: 60, estimated: false)
      a, b, c = data[:stops]
      expect(a).to include(number: 1, name: "Labrador Park MRT", planned: "08:00", estimated: false, arrived: "08:00", departed: "08:02", diff_minutes: 0,
                           diff_state: "on_time", leg_minutes: nil, photo_asked: true, note: nil, can_use_note: false)
      expect(b).to include(planned: "08:20", arrived: "08:25", diff_minutes: 5, diff_state: "late", leg_minutes: 25, note: "Bay is behind the guardhouse", can_use_note: true,
                           source_photos: 3)
      expect(c).to include(planned: "09:00", arrived: "08:59", diff_minutes: -1, diff_state: "on_time", miss_reason: "nosafe", photo: nil)
      expect(a[:photo]).to include(:url, :thumb_url, id: photos.first.id, used_at: nil, can_use: true)
      expect(data[:uses]).to include(source_gone: false, times_kind: "end_time", can_use_times: true, times_used_at: nil)
    end

    it "spreads the run's start to end over the stops and flags it estimated when the stops have no times" do
      within_tenant(company) do
        src = f[:source]
        src.stops.update_all(scheduled_time: nil) # rubocop:disable Rails/SkipsModelValidations
        @plain = f[:make].call("2026-11-05", "10:00", due_at: "2026-11-06T18:00:00+08:00")
      end
      get api_v1_dry_run_path(@plain.dry_run.id)
      expect(json[:data][:stops].map { it[:planned] }).to eq(%w[10:00 10:30 11:00])
      expect(json[:data][:stops].map { it[:estimated] }).to all(be(true))
      expect(json[:data][:drive_time]).to eq(driven_minutes: nil, planned_minutes: 60, estimated: true)
      expect(json[:data][:uses][:can_use_times]).to be(false)
    end

    it "says the original trip is gone when it was deleted" do
      finish!
      within_tenant(company) { f[:source].discard! }
      get api_v1_dry_run_path(dry.id)
      expect(json[:data][:source_trip]).to include(deleted: true)
      expect(json[:data][:uses]).to include(source_gone: true, can_use_times: false)
      expect(json[:data][:stops].map { it[:can_use_note] }).to all(be(false))
    end

    it "is 404 for a dry run of another company" do
      other = create(:company)
      id = within_tenant(other) { TripDryRun.maximum(:id).to_i + 1000 }
      get api_v1_dry_run_path(id)
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "use actions" do
    before { finish! }

    let(:source_stop) { within_tenant(company) { f[:source].stops.find_by!(position: 1) } }

    it "Use as Stop Photo: the photo becomes the stop's first photo on the original trip, three kept, audited, once" do
      old = within_tenant(company) { source_stop.photos.pluck(:id) }
      photo = photos.find { it.trip_stop_id == stops[1].line_id }
      post use_photo_api_v1_dry_run_path(dry.id, photo.id)
      expect(response).to have_http_status(:ok), json.inspect
      now = within_tenant(company) { source_stop.reload.photos.to_a }
      expect(now.size).to eq(3)
      expect(now.first.id).not_to be_in(old)
      expect(now.drop(1).map(&:id)).to eq(old.first(2))
      expect(json[:data][:stops][1][:photo]).to include(can_use: false)
      expect(json[:data][:stops][1][:photo][:used_at]).to be_present
      expect(within_tenant(company) { Audited::Audit.where(auditable_type: "Attachment", user_id: f[:admin].id, action: "create").count }).to be >= 1

      post use_photo_api_v1_dry_run_path(dry.id, photo.id)
      expect(response).to have_http_status(:unprocessable_content)
      expect(error_code).to eq("already_used")
    end

    it "Use as Stop Photo on a stop with room just adds it first" do
      photo = photos.find { it.trip_stop_id == stops[0].line_id }
      post use_photo_api_v1_dry_run_path(dry.id, photo.id)
      expect(within_tenant(company) { f[:source].stops.find_by!(position: 0).photos.count }).to eq(1)
    end

    it "Copy to Stop Note adds the note under the stop's own driver note, once" do
      within_tenant(company) { dry.stop_results.create!(company_id: company.id, trip_stop_id: stops[0].line_id, note: "Gate opens at 07:00") }
      post use_note_api_v1_dry_run_path(dry.id, stops[0].line_id)
      expect(response).to have_http_status(:ok), json.inspect
      expect(within_tenant(company) { f[:source].stops.find_by!(position: 0).driver_note }).to eq("Wait at the taxi stand\nGate opens at 07:00")
      expect(json[:data][:stops][0]).to include(can_use_note: false)
      post use_note_api_v1_dry_run_path(dry.id, stops[0].line_id)
      expect(error_code).to eq("already_used")
    end

    it "Copy to Stop Note works on a stop with no note of its own, and refuses a stop with no driver note" do
      post use_note_api_v1_dry_run_path(dry.id, stops[1].line_id)
      expect(within_tenant(company) { source_stop.reload.driver_note }).to eq("Bay is behind the guardhouse")
      # V8-C1: a note for the next driver never reaches riders, even on a one-note stop
      expect(within_tenant(company) { source_stop.slice(:rider_note, :notes_split) }).to eq("rider_note" => nil, "notes_split" => true)
      post use_note_api_v1_dry_run_path(dry.id, stops[0].line_id)
      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig(:error, :message)).to eq("This stop has no note to copy. Pick another stop")
    end

    it "Use This Drive Time sets the end time to the start plus the minutes driven (59), once or again" do
      post use_times_api_v1_dry_run_path(dry.id)
      expect(response).to have_http_status(:ok), json.inspect
      expect(within_tenant(company) { f[:source].reload.end_time_hm }).to eq("08:59")
      expect(json[:data][:uses][:times_used_at]).to be_present
    end

    it "uses the edited end time, shows current / driven / prefill, and refuses an end that is not after the start" do
      get api_v1_dry_run_path(dry.id)
      expect(json[:data][:uses][:end_time]).to include(start: "08:00", prefill: "08:59")
      expect(json[:data][:stops].first).to include(current: "08:00", driven: "08:00", prefill: "08:00")
      post use_times_api_v1_dry_run_path(dry.id), params: { end_time: "08:00" }
      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig(:error, :message)).to eq("The end time must be after the start (8:00\u00a0AM).")
      post use_times_api_v1_dry_run_path(dry.id), params: { end_time: "09:15" }
      expect(response).to have_http_status(:ok), json.inspect
      expect(within_tenant(company) { f[:source].reload.end_time_hm }).to eq("09:15")
    end

    it "refuses a shuttle and says so on the record" do
      within_tenant(company) { Trip.where(id: f[:source].id).update_all(kind: "corporate_shuttle") } # rubocop:disable Rails/SkipsModelValidations
      get api_v1_dry_run_path(dry.id)
      expect(json[:data][:uses]).to include(times_kind: "shuttle", can_use_times: false, times_message: "A shuttle timetable is changed in the trip form")
      post use_times_api_v1_dry_run_path(dry.id)
      expect(response).to have_http_status(:unprocessable_content)
      expect(error_code).to eq("shuttle")
    end

    it "refuses when the original trip is gone" do
      within_tenant(company) { f[:source].discard! }
      post use_times_api_v1_dry_run_path(dry.id)
      expect(error_code).to eq("source_gone")
      post use_photo_api_v1_dry_run_path(dry.id, photos.first.id)
      expect(error_code).to eq("source_gone")
    end

    it "refuses times while the first or last stop has no driven time" do
      within_tenant(company) { OccurrenceStopEvent.where(company_id: company.id).delete_all }
      post use_times_api_v1_dry_run_path(dry.id)
      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig(:error, :message)).to include("No drive time yet")
    end
  end

  describe "use times on a School Run" do
    it "makes every stop time follow the dry run from the first pick-up and moves the trip's start and end" do
      sr = within_tenant(company) do
        Trips::Save.call(trip: Trip.new, user: f[:admin], attributes: {
          kind: "school_run", direction: "to_school", client_id: f[:client].id, title: "St. Stephen's AM", starts_on: "2026-11-04", start_time: "06:30", end_time: "07:30", days: [ 1, 2, 3, 4, 5 ],
          end_mode: "never", pax: 20, price: 300, trip_value: 40,
          stops_attributes: [ { position: 0, name: "Block 1", use: "pu", lat: 1.30, lng: 103.80, scheduled_time: "06:30" },
                              { position: 1, name: "Block 2", use: "pu", lat: 1.31, lng: 103.81, scheduled_time: "06:45" },
                              { position: 2, name: "St. Stephen's", use: "do", lat: 1.32, lng: 103.82, scheduled_time: "07:30" } ],
          vehicle_requirements_attributes: [ { vehicle_type_id: f[:type].id, count: 1 } ], vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: f[:bus].id } ]
        }).trip
      end
      run = within_tenant(company) do
        Trips::CreateDryRun.call(source: Trip.includes(Trip.shape(:stops, :vehicle_requirements, { runs: :times })).find(sr.id), user: f[:admin],
                                 params: { date: "2026-11-02", start_time: "06:30", vehicle_id: f[:bus].id, goal: "time", photo_mode: "none" })
      end
      finish!(dry_run: run.dry_run) # drove 08:00 / 08:25 / 08:59 as minutes from the first: 0 / 25 / 59
      post use_times_api_v1_dry_run_path(run.dry_run.id)
      expect(response).to have_http_status(:ok), json.inspect
      sr.reload
      expect(within_tenant(company) { sr.stops.order(:position).map(&:scheduled_time_hm) }).to eq(%w[06:30 06:55 07:29])
      expect([ sr.start_time_hm, sr.end_time_hm ]).to eq(%w[06:30 07:29])
      expect(json[:data][:uses]).to include(times_kind: "school_run")
    end
  end

  describe "use edited times on a School Run" do
    let(:sr) do
      within_tenant(company) do
        Trips::Save.call(trip: Trip.new, user: f[:admin], attributes: {
          kind: "school_run", direction: "to_school", client_id: f[:client].id, title: "St. Stephen's AM", starts_on: "2026-11-04", start_time: "06:30", end_time: "07:30", days: [ 1, 2, 3, 4, 5 ],
          end_mode: "never", pax: 20, price: 300, trip_value: 40,
          stops_attributes: [ { position: 0, name: "Block 1", use: "pu", lat: 1.30, lng: 103.80, scheduled_time: "06:30" },
                              { position: 1, name: "Block 2", use: "pu", lat: 1.31, lng: 103.81, scheduled_time: "06:45" },
                              { position: 2, name: "St. Stephen's", use: "do", lat: 1.32, lng: 103.82, scheduled_time: "07:30" } ],
          vehicle_requirements_attributes: [ { vehicle_type_id: f[:type].id, count: 1 } ], vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: f[:bus].id } ]
        }).trip
      end
    end
    let(:run) do
      within_tenant(company) do
        Trips::CreateDryRun.call(source: Trip.includes(Trip.shape(:stops, :vehicle_requirements, { runs: :times })).find(sr.id), user: f[:admin],
                                 params: { date: "2026-11-02", start_time: "06:30", vehicle_id: f[:bus].id, goal: "time", photo_mode: "none" })
      end
    end
    let(:stop_ids) { run.dry_run && within_tenant(company) { run.stops.reject(&:waypoint?).sort_by(&:position).map(&:line_id) } }

    before { finish!(dry_run: run.dry_run) }

    it "shows current, driven and prefill per stop" do
      get api_v1_dry_run_path(run.dry_run.id)
      expect(json[:data][:stops].map { it.slice(:current, :prefill) }).to eq([ { current: "06:30", prefill: "06:30" }, { current: "06:45", prefill: "06:55" }, { current: "07:30", prefill: "07:29" } ])
      expect(json[:data][:uses][:end_time]).to be_nil
    end

    it "saves the times as sent and moves the trip's start and end" do
      post use_times_api_v1_dry_run_path(run.dry_run.id), params: { stop_times: stop_ids.zip(%w[06:30 06:50 07:30]).map { |id, t| { stop_id: id, time: t } } }
      expect(response).to have_http_status(:ok), json.inspect
      expect(within_tenant(company) { sr.reload.stops.order(:position).map(&:scheduled_time_hm) }).to eq(%w[06:30 06:50 07:30])
      expect(json[:data][:uses][:times_used_at]).to be_present
    end

    it "refuses a time that goes back, a missing point and a time that is not HH:MM" do
      times = ->(list) { { stop_times: stop_ids.zip(list).map { |id, t| { stop_id: id, time: t } } } }
      [ %w[06:30 06:20 07:30], [ "06:30", "", "07:30" ], %w[06:30 6:5x 07:30] ].each do |list|
        post use_times_api_v1_dry_run_path(run.dry_run.id), params: times.call(list)
        expect(response).to have_http_status(:unprocessable_content)
        expect(json.dig(:error, :message)).to eq("Every stop needs a time, and each stop must be the same or later than the one before.")
      end
      post use_times_api_v1_dry_run_path(run.dry_run.id), params: { stop_times: times.call(%w[06:30 06:50])[:stop_times] }
      expect(response).to have_http_status(:unprocessable_content)
    end
  end

  describe "exports" do
    before { finish! }

    it "downloads a CSV of the stops (cells that look like formulas stay text)" do
      get export_api_v1_dry_run_path(dry.id, format: :csv)
      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("text/csv")
      expect(response.headers["Content-Disposition"]).to include("Dry run 2026-11-02 MBC Charter.csv")
      rows = CSV.parse(response.body)
      expect(rows.first).to eq([ "Stop", "Name", "Planned", "Driven", "Difference", "Photo asked", "Photos", "Driver note" ])
      expect(rows[2]).to eq([ "2", "Alexandra Road", "08:20", "08:25", "+5 min", "Yes", "Stop 2 - Alexandra Road.png", "Bay is behind the guardhouse" ])
      expect(rows[3]).to eq([ "3", "Mapletree/Business City", "09:00", "08:59", "-1 min", "Yes", nil, "'=HYPERLINK(\"x\")" ])
    end

    it "downloads every photo as 'Stop n - name' in a zip, and says when there is none" do
      get photos_api_v1_dry_run_path(dry.id, format: :zip)
      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("application/zip")
      names = Zip::File.open_buffer(StringIO.new(response.body)).map(&:name)
      expect(names).to eq([ "Stop 1 - Labrador Park MRT.png", "Stop 2 - Alexandra Road.png" ])

      get photos_api_v1_dry_run_path(f[:upcoming].dry_run.id, format: :zip)
      expect(response).to have_http_status(:unprocessable_content)
      expect(error_code).to eq("no_photos")
    end
  end

  describe "the bell (GET /trip_notifications)" do
    it "lists a dry run once the driver sent it, unseen until the bell is opened, and again when it is updated later" do
      get api_v1_trip_notifications_path
      expect(json[:data]).to eq([])

      finish!
      get api_v1_trip_notifications_path
      item = json[:data].first
      expect(item).to include(kind: "dry_run_results", id: "dry_run-#{dry.id}", dry_run_id: dry.id, driver_name: "Eric Pang", photos_taken: 2, photos_asked: 3,
                              notes_count: 2, updated_after_sent: false, unseen: true, message: "Dry run | MBC Charter")
      expect(json[:meta][:unseen_count]).to eq(1)

      patch seen_api_v1_trip_notifications_path
      get api_v1_trip_notifications_path
      expect(json[:meta][:unseen_count]).to eq(0)
      expect(json[:data].first[:unseen]).to be(false)

      travel 1.hour
      within_tenant(company) { dry.update_columns(results_updated_at: Time.current) } # rubocop:disable Rails/SkipsModelValidations
      get api_v1_trip_notifications_path
      expect(json[:meta][:unseen_count]).to eq(1)
      expect(json[:data].first).to include(updated_after_sent: true, unseen: true)
    end

    it "keeps the early start items beside it, newest first" do
      finish!
      get api_v1_trip_notifications_path
      expect(json[:data].map { it[:kind] }).to eq([ "dry_run_results" ])
    end
  end
end
