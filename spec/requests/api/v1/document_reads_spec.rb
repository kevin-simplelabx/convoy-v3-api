require "rails_helper"

# V8-E1 Fill with Convoy AI (trip_fill) and V8-E2 Stop, progress and the 150 s limit, through the API.
RSpec.describe "Document reads" do
  include ActiveJob::TestHelper

  let(:company) { create(:company) }
  let(:user) { create(:user, company:) }
  let(:list) do
    { is_route_list: true, label: "AM 13", session: "am", school: "Red Swastika School", school_address: "", start_date: "2027-01-04",
      arrive_by: "07:20", leave_by: "", notes: "",
      rows: [ { name: "Lim Jia Hui", class_name: "P3", address: "Blk 443A Bedok North", postal: "461443", time: "06:40", point: "",
                parent_name: "", phone: "91234567", phone2: "", note: "" } ] }
  end

  before do
    travel_to Time.zone.local(2026, 12, 23, 9, 0)
    sign_in_as(user)
    stub_const("Ai::Extract::TICK", 0.02)
  end

  def fill(reply, **params)
    fake_claude.reply = reply
    perform_enqueued_jobs { post api_v1_document_reads_path, params: { kind: "trip_fill", input_text: "AM 13 list ..." }.merge(params) }
    expect(response).to have_http_status(:accepted), json.inspect
    get api_v1_document_read_path(json.dig(:data, :id))
    json[:data]
  end

  it "reads pasted text as a route list, keeps it as a Pasted list and fills a new School Run from it" do
    data = fill({ kind: "route_list", trip_request: nil, route_list: list }, prefer: "route_list", context: "trip")
    expect(data).to include(kind: "trip_fill", status: "done", prefer: "route_list", context: "trip", source_name: "Pasted list 23/12/2026")
    expect(data[:result]).to include(kind: "route_list")
    expect(data[:progress]).to include(stage: "done")

    post api_v1_route_list_review_path, params: { document_read_id: data[:id] }, as: :json
    expect(response).to have_http_status(:ok), json.inspect
    expect(json.dig(:data, :trip_attributes)).to include(route_list_name: "Pasted list 23/12/2026", title: "Red Swastika School AM 13")
  end

  it "answers what to do for an old .xls or a file it cannot read, before any Claude call" do
    xls = Rack::Test::UploadedFile.new(StringIO.new("x"), "application/vnd.ms-excel", original_filename: "AM13.xls")
    post api_v1_document_reads_path, params: { kind: "trip_fill", file: xls }
    expect(response).to have_http_status(:unprocessable_content)
    expect(json[:error][:fields]).to eq([ { field: "file", code: "old_excel", message: "The file AM13.xls is an old Excel file. Save it as .xlsx or CSV, then try again" } ])

    docx = Rack::Test::UploadedFile.new(StringIO.new("x"), "application/msword", original_filename: "list.docx")
    post api_v1_document_reads_path, params: { kind: "route_list", file: docx }
    expect(json.dig(:error, :fields, 0)).to include(code: "file_type", message: start_with("The file list.docx is not a PDF, Excel, photo or CSV file"))
    expect(fake_claude.requests).to be_empty
  end

  it "refuses kind route_list when Route List Import is off" do
    company.update!(route_list_import_enabled: false)
    post api_v1_document_reads_path, params: { kind: "route_list", input_text: "list" }
    expect(response).to have_http_status(:forbidden)
    expect(json[:error]).to include(code: "route_list_import_off", message: "Route List Import is not turned on for your company. Ask Convoy to turn it on")
  end

  it "fails a route list read in New Booking with where to add it" do
    data = fill({ kind: "route_list", trip_request: nil, route_list: nil }, context: "booking")
    expect(data).to include(status: "failed", error: "This is a school bus route list. Open Scheduler, New Trip, and add it there", result: nil)
  end

  describe "Stop" do
    let(:read) { within_tenant(company) { DocumentRead.create!(kind: "trip_fill", input_text: "msg", user:) } }

    it "only the user who started it may stop it; a stopped read never gets a result" do
      sign_in_as(create(:user, company:))
      post cancel_api_v1_document_read_path(read)
      expect(response).to have_http_status(:not_found)

      sign_in_as(user)
      post cancel_api_v1_document_read_path(read)
      expect(json[:data]).to include(status: "cancelled", progress: nil)
      expect(json.dig(:data, :cancelled_at)).to be_present

      fake_claude.reply = { kind: "neither", trip_request: nil, route_list: nil }
      within_tenant(company) { DocumentReadJob.perform_now(company.id, read.id) }
      expect(read.reload).to have_attributes(status: "cancelled", result: nil)
      expect(fake_claude.requests).to be_empty
    end

    it "closes the stream of a read in progress and writes nothing after it" do
      fake_claude.reply = { kind: "route_list", trip_request: nil, route_list: list }
      fake_claude.hold_after = 1
      stopper = Thread.new do
        sleep 0.2
        ActsAsTenant.without_tenant { DocumentRead.where(id: read.id).update_all(status: "cancelled") }
      end
      within_tenant(company) { read.perform! }
      stopper.join

      expect(fake_claude.closed).to be(true)
      expect(read.reload).to have_attributes(status: "cancelled", result: nil, error: nil)
      expect(read.progress).to include("stage" => "answering", "found" => a_hash_including("kind" => "route_list", "label" => "AM 13"))
    end
  end

  describe "time limit" do
    it "stops a read after 150 s and says it took too long" do
      read = within_tenant(company) { DocumentRead.create!(kind: "log_card", input_text: "card", user:) }
      fake_claude.reply = { is_log_card: true, plate: "PD3318K" }
      fake_claude.hold_after = 1
      # In time at the start and at the first tick, then past the limit (the clock is frozen in specs).
      allow(read).to receive(:deadline).and_return(1.minute.from_now, 1.minute.from_now, 1.second.ago)
      within_tenant(company) { read.perform! }

      expect(fake_claude.closed).to be(true)
      expect(read.reload).to have_attributes(status: "failed", error: "It took too long. Try again, or fill in the details yourself")
    end

    it "fails stuck pending reads in the poll and in the sweeper" do
      a, b = within_tenant(company) { Array.new(2) { DocumentRead.create!(kind: "trip_fill", input_text: "x", user:) } }
      travel 4.minutes
      get api_v1_document_read_path(a)
      expect(json[:data]).to include(status: "failed", error: "It took too long. Try again, or fill in the details yourself")

      DocumentReadsSweepJob.perform_now
      expect(b.reload).to be_failed
    end
  end
end
