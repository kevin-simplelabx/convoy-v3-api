require "rails_helper"

# V5-B1: Driver Time Off follows the driver to every bus they drive that day (default driver schedule + replacements naming
# them); runs on that bus at that time are "to decide" until kept; runs are never moved.
RSpec.describe "Driver Time Off" do
  let(:company) { create(:company) }
  let(:admin) { create(:user, company:, name: "Mei Ling") }
  let!(:f) do
    within_tenant(company) do
      kumar = create(:driver, name: "Kumar")
      siti = create(:driver, name: "Siti")
      a = create(:vehicle, plate: "PD3318K")
      b = create(:vehicle, plate: "PD4472H")
      c = create(:vehicle, plate: "PE1290S")
      a.driver_schedules.create!(driver: kumar, starts_on: Date.new(2026, 10, 1))
      b.driver_schedules.create!(driver: siti, starts_on: Date.new(2026, 10, 1))
      { a:, b:, c:, kumar:, siti:, client: create(:client, name: "Google"), type: create(:vehicle_type) }
    end
  end
  let(:pdf) { fixture_file_upload("sample.pdf", "application/pdf") }

  before do
    travel_to Time.zone.local(2026, 11, 2, 6, 0) # Monday
    sign_in_as(admin)
  end

  def create_trip(vehicle:, start_time: "08:00", end_time: "09:00")
    post api_v1_trips_path, params: { trip: {
      kind: "ad_hoc", client_id: f[:client].id, starts_on: "2026-10-26", days: [ 1, 2, 3, 4, 5 ], end_mode: "never",
      start_time:, end_time:, price: 100, trip_value: 1,
      stops_attributes: [ { position: 0, name: "Jurong East", use: "pu" }, { position: 1, name: "MBC", use: "do" } ],
      vehicle_requirements_attributes: [ { vehicle_type_id: f[:type].id, count: 1 } ],
      vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: vehicle.id } ]
    } }, as: :json
    expect(response).to have_http_status(:created), json.inspect
    json.dig(:data, :id)
  end

  def add(**attrs)
    post api_v1_driver_time_offs_path, params: { driver_time_off: { driver_id: f[:kumar].id, kind: "medical", starts_on: "2026-11-04",
                                                                     start_time: "08:30", end_time: "10:00" }.merge(attrs) }, as: :json
    json
  end

  def scheduler(from, to = from)
    get api_v1_scheduler_path, params: { from:, to: }
    expect(response).to have_http_status(:ok), json.inspect
    json[:data]
  end

  def blocks(data) = data[:blocks].map { [ it[:date], it[:vehicle_id] ] }

  it "adds a time off with files, fits dates / times per kind, edits, removes a file and deletes" do
    post api_v1_driver_time_offs_path, params: { driver_time_off: { driver_id: f[:kumar].id, kind: "medical", starts_on: "2026-11-04", ends_on: "2026-11-09",
                                                                     start_time: "08:30", end_time: "10:00", note: " Dental check " }, files: [ pdf ] }
    expect(response).to have_http_status(:created), json.inspect
    data = json[:data]
    expect(data).to include(kind: "medical", group: "Time Off", label: "Time Off | Medical Appointment", starts_on: "2026-11-04", ends_on: "2026-11-04",
                            start_time: "08:30", end_time: "10:00", all_day: false, note: "Dental check", files_count: 1, by: "Mei Ling",
                            driver: { kind: "own", id: f[:kumar].id, name: "Kumar" })
    expect(data[:files]).to contain_exactly(include(name: "sample.pdf", content_type: "application/pdf"))
    get data.dig(:files, 0, :url)
    expect(response).to have_http_status(:ok)

    # Leave kinds have fixed times; only Whole Day has a To date (earlier = the From date)
    expect(add(kind: "leave_pm", start_time: "01:00", end_time: "02:00", ends_on: "2026-11-06")[:data])
      .to include(start_time: "12:00", end_time: "24:00", ends_on: "2026-11-04", all_day: false)
    expect(add(kind: "leave_day", ends_on: "2026-11-06")[:data]).to include(start_time: "00:00", end_time: "24:00", ends_on: "2026-11-06", all_day: true)
    expect(add(kind: "leave_day", ends_on: "2026-11-01")[:data]).to include(ends_on: "2026-11-04")

    expect(add(driver_id: nil).dig(:error, :message)).to eq("Pick the driver")
    expect(add(starts_on: nil).dig(:error, :message)).to eq("Pick the date")
    expect(add(start_time: "10:00", end_time: "09:00").dig(:error, :message)).to eq("Enter a start and end time, with the end after the start")
    expect(add(kind: "personal", end_time: nil).dig(:error, :message)).to eq("Enter a start and end time, with the end after the start")
    within_tenant(company) { f[:siti].update_columns(status: "past") }
    expect(add(driver_id: f[:siti].id).dig(:error, :message)).to match(a_string_ending_with("is not an active driver. Pick an active driver"))

    patch api_v1_driver_time_off_path(data[:id]), params: { driver_time_off: { kind: "personal", note: "" }, remove_file_ids: [ data.dig(:files, 0, :id) ],
                                                            files: Array.new(5) { pdf } }
    expect(response).to have_http_status(:ok), json.inspect
    expect(json[:data]).to include(kind: "personal", label: "Time Off | Personal Matters", note: nil, files_count: 5)

    patch api_v1_driver_time_off_path(data[:id]), params: { driver_time_off: { note: "x" }, files: [ pdf ] }
    expect(response).to have_http_status(:unprocessable_content)
    expect(json[:error]).to include(code: "too_many_files", message: "A time off keeps up to 5 files. Remove one before adding another")

    delete api_v1_driver_time_off_path(data[:id])
    expect(response).to have_http_status(:no_content)
    expect(within_tenant(company) { [ DriverTimeOff.count, Attachment.where(attachable_type: "DriverTimeOff").count ] }).to eq([ 3, 0 ])
  end

  it "follows the driver: default schedule changes mid-range, a switch during the day, replacements of each kind" do
    within_tenant(company) do
      f[:a].driver_schedules.create!(driver: f[:siti], starts_on: Date.new(2026, 11, 5), start_time: "13:00")
      f[:b].driver_schedules.create!(driver: f[:kumar], starts_on: Date.new(2026, 11, 5), start_time: "13:00") # Kumar switches A -> B at 13:00
      # Driver Away: Kumar covers Siti on bus C on the 6th; Vehicle Down: Kumar takes bus C on the 9th
      f[:c].driver_schedules.create!(driver: f[:siti], starts_on: Date.new(2026, 10, 1))
      Replacement.create!(kind: "drv", scope: "range", original_vehicle: f[:c], starts_on: Date.new(2026, 11, 6), ends_on: Date.new(2026, 11, 6), driver: f[:kumar])
      Replacement.create!(kind: "veh", scope: "range", original_vehicle: f[:a], vehicle: f[:c], starts_on: Date.new(2026, 11, 9), ends_on: Date.new(2026, 11, 9),
                          driver: f[:kumar])
    end
    id = add(kind: "leave_day", ends_on: "2026-11-09").dig(:data, :id)

    a, b, c = f.values_at(:a, :b, :c).map(&:id)
    data = scheduler("2026-11-03", "2026-11-09")[:time_offs].sole
    expect(blocks(data)).to eq([ [ "2026-11-04", a ], [ "2026-11-05", a ], [ "2026-11-05", b ], [ "2026-11-06", b ], [ "2026-11-06", c ],
                                 [ "2026-11-07", b ], [ "2026-11-08", b ], [ "2026-11-09", b ], [ "2026-11-09", c ] ])
    expect(data[:blocks].first).to include(start_time: "00:00", end_time: "24:00", to_decide: 0)

    # Only the dates asked for; no bus = no block, still listed
    expect(blocks(scheduler("2026-11-05")[:time_offs].sole)).to eq([ [ "2026-11-05", a ], [ "2026-11-05", b ] ])
    within_tenant(company) { DriverTimeOff.find(id).update!(driver: create(:driver, name: "Spare")) }
    expect(scheduler("2026-11-05")[:time_offs].sole).to include(blocks: [], overlaps: [], to_decide: 0)
  end

  it "marks overlapping runs to decide until kept; the run carries time_off while not kept" do
    create_trip(vehicle: f[:a])                                            # 08:00-09:00 on Kumar's bus
    create_trip(vehicle: f[:a], start_time: "10:00", end_time: "11:00")  # after the time off
    create_trip(vehicle: f[:b], start_time: "08:30", end_time: "09:30")  # Siti's bus
    id = add[:data][:id]

    day = scheduler("2026-11-04")
    data = day[:time_offs].sole
    run = day[:occurrences].find { it[:vehicle_id] == f[:a].id && it[:start_time] == "08:00" }
    expect(data[:blocks]).to eq([ { date: "2026-11-04", vehicle_id: f[:a].id, start_time: "08:30", end_time: "10:00", to_decide: 1 } ])
    expect(data[:overlaps]).to eq([ { occurrence_id: run[:id], date: "2026-11-04", vehicle_id: f[:a].id, key: run[:key], title: run[:title],
                                      start_time: "08:00", end_time: "09:00", kept: false } ])
    expect(data[:to_decide]).to eq(1)
    expect(run[:time_off]).to eq(id:, driver_name: "Kumar", kind: "medical", label: "Time Off | Medical Appointment", from: "08:30", to: "10:00")
    expect(day[:occurrences].reject { it[:id] == run[:id] }.pluck(:time_off)).to all(be_nil)

    other = day[:occurrences].find { it[:start_time] == "10:00" }
    put keep_api_v1_driver_time_off_path(id, occurrence_id: other[:id]), params: { date: "2026-11-04" }, as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(json.dig(:error, :code)).to eq("not_overlapping")

    put keep_api_v1_driver_time_off_path(id, occurrence_id: run[:id]), params: { date: "2026-11-04" }, as: :json
    expect(response).to have_http_status(:ok), json.inspect
    expect(json[:data]).to include(to_decide: 0, overlaps: [ include(occurrence_id: run[:id], kept: true) ])
    put keep_api_v1_driver_time_off_path(id, occurrence_id: run[:id]), params: { date: "2026-11-04" }, as: :json # again: no-op
    expect(response).to have_http_status(:ok)
    day = scheduler("2026-11-04")
    expect(day[:time_offs].sole).to include(to_decide: 0)
    expect(day[:occurrences].find { it[:id] == run[:id] }[:time_off]).to be_nil

    delete keep_api_v1_driver_time_off_path(id, occurrence_id: run[:id]), params: { date: "2026-11-04" }, as: :json
    expect(json[:data]).to include(to_decide: 1)

    # A cancelled run is not an overlap
    patch cancel_api_v1_occurrence_path(run[:id]), params: { lock_version: run[:lock_version] }, as: :json
    expect(response).to have_http_status(:ok), json.inspect
    expect(scheduler("2026-11-04")[:time_offs].sole).to include(overlaps: [], to_decide: 0)
  end

  it "refuses a file over 5 MB with its name" do
    big = Tempfile.new([ "letter", ".pdf" ]).tap { it.write("x" * (5.megabytes + 1)); it.rewind }
    post api_v1_driver_time_offs_path, params: { driver_time_off: { driver_id: f[:kumar].id, kind: "leave_am", starts_on: "2026-11-04" },
                                                 files: [ Rack::Test::UploadedFile.new(big.path, "application/pdf", original_filename: "letter.pdf") ] }
    expect(response).to have_http_status(:unprocessable_content)
    expect(json[:error]).to include(code: "file_too_big", message: "letter.pdf is over 5 MB. Choose a smaller file")
    expect(within_tenant(company) { DriverTimeOff.count }).to eq(0)
  end

  it "lists by dates, and Convoy Admin only views" do
    id = add[:data][:id]
    get api_v1_driver_time_offs_path, params: { from: "2026-11-02", to: "2026-11-08" }
    expect(json[:data].sole).to include(id:, blocks: [ include(date: "2026-11-04", vehicle_id: f[:a].id) ])
    get api_v1_driver_time_offs_path, params: { driver_id: f[:siti].id }
    expect(json[:data]).to be_empty

    integration_session.bearer_token = nil
    sign_in_as(create(:user, :convoy_admin))
    patch api_v1_session_path, params: { company_id: company.id }, as: :json
    get api_v1_driver_time_off_path(id)
    expect(response).to have_http_status(:ok)
    delete api_v1_driver_time_off_path(id)
    expect(response).to have_http_status(:forbidden)
  end

  it "prefills the maintenance end from the picked range, else start + 2 hours" do
    get new_api_v1_maintenance_visit_path, params: { vehicle_id: f[:a].id, date: "2026-11-04", start_time: "05:15", end_time: "07:15" }
    expect(json[:data]).to include(start_time: "05:15", end_time: "07:15", driver_id: f[:kumar].id)
    get new_api_v1_maintenance_visit_path, params: { vehicle_id: f[:a].id, date: "2026-11-04", start_time: "23:00" }
    expect(json[:data]).to include(end_time: "23:59")
  end
end
