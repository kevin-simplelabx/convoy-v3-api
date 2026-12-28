require "rails_helper"

# V5-A2: This Date Only keeps why the time changed (note + files) while the run is off its usual time; Back to the usual
# time and Every Run From drop it; the driver sees the change on that date only and gets "Time changed".
RSpec.describe "Scheduler one-date time change: why and attachments" do
  let(:company) { create(:company) }
  let(:admin) { create(:user, company:, name: "Mei Ling") }
  let!(:f) do
    within_tenant(company) do
      kumar = create(:driver, name: "Kumar", phone: "+6591234567")
      a = create(:vehicle, plate: "PD6604E", seats: 40)
      a.driver_schedules.create!(driver: kumar, starts_on: Date.new(2026, 10, 1))
      school = School.create!(name: "St. Stephen's School", short_name: "SSS")
      plan = school.plans.create!(name: "Term 4 PM", session: "pm", effective_from: Date.new(2026, 10, 1))
      route = plan.routes.create!(number: 1, label: "PM 1", start_time: "13:00", end_time: "13:50", riders_count: 23)
      route.stops.create!(position: 0, name: "St. Stephen's School", scheduled_time: "13:00", riders_count: 23)
      route.stops.create!(position: 1, name: "Blk 101 Bedok North", scheduled_time: "13:30", riders_count: 12)
      route.vehicle_changes.create!(vehicle: a, effective_from: Date.new(2026, 10, 1))
      { a:, kumar:, route:, client: create(:client, name: "Google"), type: create(:vehicle_type) }
    end
  end
  let(:pdf) { fixture_file_upload("sample.pdf", "application/pdf") }

  before do
    travel_to Time.zone.local(2026, 11, 2, 5, 0)
    within_tenant(company) { Occurrences::Sync.call(routes: [ f[:route] ]) }
    sign_in_as(admin)
  end

  def route_run(date)
    get api_v1_occurrences_path, params: { date: }
    json[:data].find { |o| o[:school_route_id] == f[:route].id }
  end

  def change_time(occ, **params)
    patch time_api_v1_occurrence_path(occ[:id]), params: { lock_version: occ[:lock_version], **params }, as: :json
    expect(response).to have_http_status(:ok), json.inspect
    json[:data]
  end

  def stored = within_tenant(company) { OccurrenceTimeChange.all.to_a }

  it "keeps one time change per run: changes add up, by / at are the latest, the note stays; the grid has the count, the drawer the files" do
    occ = change_time(route_run("2026-11-04"), scope: "today", start_time: "12:15", note: "Early dismissal for Sports Day")
    expect(occ[:time_change]).to include(from: "13:00", to: "12:15", minutes: -45, note: "Early dismissal for Sports Day", by: "Mei Ling",
                                         files_count: 0, files: [])

    post time_files_api_v1_occurrence_path(occ[:id]), params: { file: pdf }
    expect(response).to have_http_status(:created), json.inspect
    expect(json.dig(:data, :time_change, :files)).to contain_exactly(include(name: "sample.pdf", content_type: "application/pdf"))
    get json.dig(:data, :time_change, :files, 0, :url)
    expect(response).to have_http_status(:ok)

    integration_session.bearer_token = nil
    sign_in_as(create(:user, company:, name: "Raj"))
    travel 1.hour
    occ = change_time(route_run("2026-11-04"), scope: "today", start_time: "12:30")
    expect(occ[:time_change]).to include(from: "13:00", to: "12:30", minutes: -30, note: "Early dismissal for Sports Day", by: "Raj", files_count: 1)
    expect(stored.size).to eq(1)
    expect(stored.first.changed_at).to eq(Time.current)

    grid = route_run("2026-11-04")
    expect(grid[:time_change]).to eq(from: "13:00", to: "12:30", minutes: -30, note: "Early dismissal for Sports Day", by: "Raj",
                                     at: Time.current.as_json, files_count: 1)
    expect(route_run("2026-11-05")[:time_change]).to be_nil
  end

  it "edits the note (blank clears it) and refuses a run at its usual time" do
    occ = route_run("2026-11-04")
    patch time_note_api_v1_occurrence_path(occ[:id]), params: { note: "Sports Day" }, as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(json.dig(:error, :message)).to eq("This run is at its usual time. Change the time first, then say why")

    change_time(occ, scope: "today", start_time: "12:15")
    patch time_note_api_v1_occurrence_path(occ[:id]), params: { note: "  Sports Day  " }, as: :json
    expect(json.dig(:data, :time_change, :note)).to eq("Sports Day")
    patch time_note_api_v1_occurrence_path(occ[:id]), params: { note: "x" * 501 }, as: :json
    expect(response).to have_http_status(:unprocessable_content)
    patch time_note_api_v1_occurrence_path(occ[:id]), params: { note: "" }, as: :json
    expect(json.dig(:data, :time_change, :note)).to be_nil
  end

  it "takes up to 5 files of the allowed types, up to 5 MB each, and removes one" do
    occ = change_time(route_run("2026-11-04"), scope: "today", start_time: "12:15")
    post time_files_api_v1_occurrence_path(occ[:id]), params: { file: fixture_file_upload("route.csv", "text/csv") }
    expect(response).to have_http_status(:unprocessable_content)

    big = Tempfile.new([ "letter", ".pdf" ]).tap { it.write("x" * (5.megabytes + 1)) && it.rewind }
    post time_files_api_v1_occurrence_path(occ[:id]), params: { file: Rack::Test::UploadedFile.new(big.path, "application/pdf") }
    expect(response).to have_http_status(:unprocessable_content)

    5.times { post time_files_api_v1_occurrence_path(occ[:id]), params: { file: fixture_file_upload("photo.png", "image/png") } }
    expect(json.dig(:data, :time_change, :files_count)).to eq(5)
    post time_files_api_v1_occurrence_path(occ[:id]), params: { file: pdf }
    expect(response).to have_http_status(:unprocessable_content)
    expect(json.dig(:error, :message)).to include("Up to 5 files")

    get api_v1_occurrence_path(occ[:id])
    file_id = json.dig(:data, :time_change, :files, 0, :id)
    delete time_file_api_v1_occurrence_path(occ[:id], file_id)
    expect(response).to have_http_status(:ok)
    expect(json.dig(:data, :time_change, :files_count)).to eq(4)
  end

  it "drops the note and files with Back to the usual time, and with a change back to it" do
    occ = change_time(route_run("2026-11-04"), scope: "today", start_time: "12:15", note: "Sports Day")
    post time_files_api_v1_occurrence_path(occ[:id]), params: { file: pdf }
    occ = change_time(json[:data], scope: "reset")
    expect(occ[:time_change]).to be_nil
    expect(stored).to be_empty
    within_tenant(company) { expect(Attachment.where(attachable_type: "OccurrenceTimeChange").count).to eq(0) }

    occ = change_time(occ, scope: "today", start_time: "12:15", note: "Sports Day")
    occ = change_time(occ, scope: "today", start_time: "13:00") # the same as an Undo
    expect(occ).to include(shift_minutes: 0, time_change: nil)
    expect(stored).to be_empty
  end

  describe "Every Run From" do
    let(:trip_id) do
      post api_v1_trips_path, params: { trip: {
        kind: "ad_hoc", client_id: f[:client].id, title: "Google Shuttle", starts_on: "2026-11-02", days: [ 1, 2, 3, 4, 5 ], end_mode: "never",
        start_time: "08:00", end_time: "09:00", pax: 10,
        stops_attributes: [ { position: 0, name: "A", use: "pu" }, { position: 1, name: "B", use: "do" } ],
        vehicle_requirements_attributes: [ { vehicle_type_id: f[:type].id, count: 1 } ], vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: f[:a].id } ]
      } }, as: :json
      json.dig(:data, :id)
    end

    def run(date)
      get api_v1_occurrences_path, params: { trip_id:, date: }
      json[:data].first
    end

    it "drops the run's why when the trip is split from that date, and lands on the time picked" do
      occ = change_time(run("2026-11-05"), scope: "today", start_time: "08:20", note: "Road works")
      change_time(occ, scope: "from_here", start_time: "08:30")
      expect(run("2026-11-05")).to include(start_time: "08:30", shift_minutes: 0, time_change: nil)
      expect(run("2026-11-06")).to include(start_time: "08:30")
      expect(stored).to be_empty
    end

    it "drops the one-date changes of later runs too when the trip is split (as the prototype), and keeps earlier ones" do
      change_time(run("2026-11-03"), scope: "today", start_time: "08:10", note: "Dentist")
      change_time(run("2026-11-06"), scope: "today", start_time: "07:15", note: "Exam day")
      change_time(run("2026-11-04"), scope: "from_here", start_time: "08:30")
      expect(run("2026-11-06")).to include(start_time: "08:30", shift_minutes: 0, time_change: nil)
      expect(run("2026-11-03")).to include(start_time: "08:10", shift_minutes: 10, time_change: include(note: "Dentist"))
      expect(stored.size).to eq(1)
    end

    it "drops every run's why when the trip itself moves (first run)" do
      change_time(run("2026-11-03"), scope: "today", start_time: "08:10", note: "Road works")
      change_time(run("2026-11-02"), scope: "from_here", start_time: "07:45")
      expect(run("2026-11-03")).to include(start_time: "07:45", shift_minutes: 0, time_change: nil)
      expect(stored).to be_empty
    end
  end

  it "adds the why to a shift made before V5-A2 (no row yet: by and at unknown)" do
    occ = route_run("2026-11-04")
    within_tenant(company) { TripOccurrence.find(occ[:id]).update_columns(shift_minutes: -15, start_time: 765, overridden_fields: [ "shift_minutes" ]) }
    expect(route_run("2026-11-04")[:time_change]).to include(from: "13:00", to: "12:45", note: nil, by: nil, at: nil, files_count: 0)

    patch time_note_api_v1_occurrence_path(occ[:id]), params: { note: "Sports Day" }, as: :json
    expect(json.dig(:data, :time_change)).to include(note: "Sports Day", by: nil)
  end

  describe "Driver app" do
    it "shows the change on that date only and rings the bell with Time changed (Why when the note is there)" do
      occ = change_time(route_run("2026-11-04"), scope: "today", start_time: "12:15", note: "Early dismissal for Sports Day")
      occ = change_time(occ, scope: "today", start_time: "12:30")
      other = route_run("2026-11-05")

      kumar = driver_token("91234567")
      get api_v1_driver_app_notifications_path, headers: as(kumar)
      lines = json[:data].select { it[:kind] == "time_changed" }
      expect(lines.map { it.values_at(:title, :body) }).to eq([
        [ "Time changed: Wed 4 Nov", "SSS PM 1 now starts at 12:30\u00a0PM instead of 1:00\u00a0PM. Why: Early dismissal for Sports Day" ],
        [ "Time changed: Wed 4 Nov", "SSS PM 1 now starts at 12:15\u00a0PM instead of 1:00\u00a0PM. Why: Early dismissal for Sports Day" ]
      ])
      expect(lines.first[:run]).to include(id: occ[:id], date: "2026-11-04", open: true)

      get api_v1_driver_app_run_path(occ[:id]), headers: as(kumar)
      expect(json.dig(:data, :time_change)).to include(from: "13:00", to: "12:30", note: "Early dismissal for Sports Day", by: "Mei Ling")
      expect(json.dig(:data, :time_change)).not_to have_key(:files)
      get api_v1_driver_app_runs_path, params: { from: "2026-11-04", to: "2026-11-05" }, headers: as(kumar)
      expect(json[:data].to_h { [ it[:id], it[:time_change] ] }).to include(occ[:id] => include(to: "12:30"), other[:id] => nil)
    end

    it "leaves out Why with no note, and keeps Trip changed for a change back to the usual time" do
      occ = change_time(route_run("2026-11-02"), scope: "today", start_time: "12:15")
      change_time(occ, scope: "reset")

      kumar = driver_token("91234567")
      get api_v1_driver_app_notifications_path, headers: as(kumar)
      expect(json[:data].filter_map { [ it[:kind], it[:body] ] unless it[:kind] == "welcome" }.first(2)).to eq([
        [ "run_changed", "SSS PM 1 on today, 1:00\u00a0PM now starts at 1:00\u00a0PM." ],
        [ "time_changed", "SSS PM 1 now starts at 12:15\u00a0PM instead of 1:00\u00a0PM." ]
      ])
    end
  end
end
