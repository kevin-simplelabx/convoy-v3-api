require "rails_helper"

# Convoy App Phase 4b (D1): Bus Not Required (school bus days only, 20:00 cut-off the day before for add and remove, a new
# entry replaces the same date, read by the existing readers), School Calendar (academic year + public holidays), Contact +
# Report an Issue (IS-0001, photo, inbox line), Stop Photos (open parent requests at the child's stop, up to 3 photos with
# arrows into the OS review, one batch waiting per Family).
RSpec.describe "Convoy App School Bus: Bus Not Required, calendar, contact, stop photos" do
  let(:company) { create(:company, name: "SimpleDrive", ops_phone: "+65 6333 1234", ops_hours: "Mon to Fri, 06:00 to 19:00") }
  let(:photo) { Rack::Test::UploadedFile.new(file_fixture("photo.png"), "image/png") }
  let!(:f) do
    within_tenant(company) do
      school = School.create!(name: "St. Stephen's School", short_name: "SSS", lat: 1.3138, lng: 103.9283)
      y26 = AcademicYears::Create.call(school:, start_year: 2026, start_month: 1)
      y26.terms.first.update!(starts_on: "2026-01-02", ends_on: "2026-05-29")
      y26.terms.second.update!(starts_on: "2026-06-29", ends_on: "2026-11-19")
      y26.holidays.create!(name: "Mid-term Break", starts_on: "2026-11-09", ends_on: "2026-11-10")
      y26.special_days.create!(kind: "early_dismissal", date: "2026-11-13", time: "11:40")
      y27 = AcademicYears::Create.call(school:, start_year: 2027, start_month: 1)
      y27.terms.first.update!(starts_on: "2027-01-04", ends_on: "2027-05-28")
      create(:public_holiday, date: Date.new(2026, 11, 11), name: "Sample Day")
      stop = Stop.new(code: "BDSZ03-0001", subzone_code: "BDSZ03", name: "Blk 412 Bedok North")
      stop.all_points.build(suffix: "A", usage: "both", sizes: %w[S], primary: true, lat: 1.3236, lng: 103.93)
      stop.save!
      other = Stop.new(code: "BDSZ03-0002", subzone_code: "BDSZ03", name: "Blk 11 Chai Chee")
      other.all_points.build(suffix: "A", usage: "both", sizes: %w[S], primary: true, lat: 1.327, lng: 103.923)
      other.save!
      %w[E-1 K-9].each { school.riders.create!(rid: it, name: it == "E-1" ? "Ethan Tan" : "Kara Lim", grade: "P4", postal: "460412", am: true, pm: false, source: "manual") }
      attendant = Attendant.create!(name: "Mdm Rosnah", phone: "+65 9111 2233")
      am = school.plans.create!(name: "AM", session: "am", effective_from: Date.new(2026, 10, 1), in_use: true)
      route = am.routes.create!(number: 1, label: "AM 1", start_time: "07:00", end_time: "07:40", bus_type: "LARGE_40", seats: 40, attendant:)
      s0 = route.stops.create!(position: 0, name: "Blk 11 Chai Chee", scheduled_time: "07:00", lat: 1.327, lng: 103.923, stop_point: other.points.first)
      s1 = route.stops.create!(position: 1, name: "Blk 412 Bedok North", scheduled_time: "07:20", lat: 1.3236, lng: 103.93, stop_point: stop.points.first)
      SchoolRouteRider.create!(school_route: route, stop: s1, rid: "E-1")
      SchoolRouteRider.create!(school_route: route, stop: s0, rid: "K-9")
      route.vehicle_changes.create!(vehicle: create(:vehicle, plate: "SBA3546K", seats: 40), effective_from: Date.new(2026, 10, 1))
      { school:, route:, point: stop.points.first, other_point: other.points.first, kara: school.riders.find_by(rid: "K-9"), ethan: school.riders.find_by(rid: "E-1") }
    end
  end
  let!(:rachel) { app_user(mobile: "9188 2045", name: %w[Rachel Tan]) }
  let!(:david) { app_user(mobile: "9177 3301", name: %w[David Tan]) }
  let!(:lim) { app_user(mobile: "9122 6688", name: %w[Daniel Lim]) }
  let!(:home) do
    h = Household.create!(name: "Tan Family", postal: "460412", block: "412", street: "Bedok North Ave 2", lat: 1.3236, lng: 103.93, created_by: rachel[0])
    h.members.create!(app_account: rachel[0], status: :active, admin: true, billing_contact: true, relationship: "Mother", invited_via: :creator, joined_at: 1.day.ago)
    h.members.create!(app_account: david[0], status: :active, relationship: "Father", invited_via: :manual, joined_at: 1.day.ago)
    h
  end
  let!(:ethan) { home.dependants.create!(name: "Ethan Tan", birth_date: "2017-03-14", level: "P4", school_name: "St. Stephen's School") }
  let!(:lims) do
    h = Household.create!(name: "Lim Family", postal: "460011", block: "11", street: "Chai Chee", created_by: lim[0])
    h.members.create!(app_account: lim[0], status: :active, admin: true, billing_contact: true, relationship: "Father", invited_via: :creator, joined_at: 1.day.ago)
    h
  end
  let!(:kara) { lims.dependants.create!(name: "Kara Lim", birth_date: "2017-05-01", level: "P4", school_name: "St. Stephen's School") }

  before do
    travel_to Time.zone.local(2026, 11, 3, 10, 0) # Tuesday
    within_tenant(company) do
      fam = Family.create!(school: f[:school], household: home, code: "FAM-0001", name: "Tan Family")
      FamilyRider.create!(family: fam, school: f[:school], rid: "E-1", dependant: ethan)
      fl = Family.create!(school: f[:school], household: lims, code: "FAM-0002", name: "Lim Family")
      FamilyRider.create!(family: fl, school: f[:school], rid: "K-9", dependant: kara)
    end
  end

  def api(path, token: rachel[1], **params) = get(path, params:, headers: app_as(token))
  def absences(rid = "E-1") = within_tenant(company) { SchoolRiderAbsence.where(rid:).order(:date).to_a }
  def mark(dates, token: rachel[1], dependant: ethan, trip: "both", reason: "sick", note: nil)
    post api_v1_convoy_app_school_absences_path, params: { absence: { dependant_id: dependant.id, dates:, trip:, reason:, note: } }, headers: app_as(token), as: :json
  end

  describe "Bus Not Required" do
    it "shows the month with school bus days only, from tomorrow, and the options" do
      api(api_v1_convoy_app_school_absences_path)
      d = json[:data]
      expect(d[:kids]).to eq([ { dependant_id: ethan.id, name: "Ethan Tan", first_name: "Ethan", school: "St. Stephen's School" } ])
      expect(d[:child]).to include(dependant_id: ethan.id, sessions: [ "am" ])
      expect(d[:month]).to eq("2026-11")
      expect(d[:months]).to eq(first: "2026-11", last: "2027-03")
      states = d[:days].to_h { [ it[:date], it[:state] ] }
      expect(states.values_at("2026-11-02", "2026-11-03", "2026-11-04", "2026-11-07", "2026-11-09", "2026-11-11", "2026-11-13", "2026-11-20"))
        .to eq(%w[past today open no_service no_service no_service open no_service])
      expect(d[:cutoff]).to eq(time: "20:00", text: "Changes close at 8:00\u00a0PM the day before. For today, call the bus attendant.")
      expect(d[:options][:trips].pluck(:label)).to eq(%w[Both Pick-up Drop-off])
      expect(d[:options][:reasons].pluck(:value)).to eq(%w[sick away other])
      expect(d[:upcoming]).to eq([])
    end

    it "saves days, replaces the same date, tells only the adult who saved, and feeds the existing readers" do
      mark(%w[2026-11-05 2026-11-04], trip: "am", note: "Fever")
      expect(response).to have_http_status(:created)
      d = json[:data]
      expect(d[:message]).to eq("Saved. Driver and bus attendant notified")
      expect(d[:upcoming].pluck(:date, :trip_label, :meta, :locked)).to eq([ [ "2026-11-04", "Pick-up only", "Sick | Fever", false ],
                                                                             [ "2026-11-05", "Pick-up only", "Sick | Fever", false ] ])
      expect(d[:days].find { it[:date] == "2026-11-04" }).to include(state: "not_required", trip: "am")
      rows = absences
      expect(rows.map { [ it.date.iso8601, it.trip, it.reason, it.note, it.reported_by, it.app_account_id ] })
        .to eq([ [ "2026-11-04", "am", "sick", "Fever", "Rachel Tan", rachel[0].id ], [ "2026-11-05", "am", "sick", "Fever", "Rachel Tan", rachel[0].id ] ])

      mark(%w[2026-11-05], token: david[1], trip: "both", reason: "away")
      expect(absences.map { [ it.date.iso8601, it.trip, it.reason, it.note, it.reported_by ] })
        .to eq([ [ "2026-11-04", "am", "sick", "Fever", "Rachel Tan" ], [ "2026-11-05", "both", "away", nil, "David Tan" ] ])

      line = rachel[0].notifications.sole
      expect(line).to have_attributes(kind: "absence_recorded", title: "Bus not required recorded", body: "Ethan Tan, Wed 4 Nov and Thu 5 Nov. Sick.",
                                      target: "bus_not_required", target_id: ethan.id)
      expect(line.read_at).to be_present
      expect(david[0].notifications.sole.body).to eq("Ethan Tan, Thu 5 Nov. Away.")

      # The School page (and the Scheduler / Live Ops / Driver readers) see the day.
      travel_to Time.zone.local(2026, 11, 4, 5, 0)
      api(api_v1_convoy_app_school_path, token: app_token(mobile: "9188 2045"))
      leg = json.dig(:data, :riders, 0, :legs, 0)
      expect(leg).to include(status: "Not Required", note: "Sick | Fever")
      within_tenant(company) do
        Occurrences::Sync.call(routes: [ f[:route] ])
        occ = TripOccurrence.find_by!(school_route_id: f[:route].id, date: Date.new(2026, 11, 4))
        list = Occurrences::Passengers.call(occ, points: Occurrences::Stops.detailed(occ))
        expect(list.find { it[:id] == "E-1" }).to include(state: "bus_not_required")
      end
    end

    it "refuses today, past, non-bus days, days past the horizon, a leg the child does not ride, and closes at 20:00 the day before" do
      mark(%w[2026-11-03])
      expect(json.dig(:error, :message)).to eq("For today, call the bus attendant")
      mark(%w[2026-11-07])
      expect(json.dig(:error, :message)).to eq("There is no bus on Sat 7 Nov. Pick a school day with a bus")
      mark(%w[2026-11-04 2026-11-09])
      expect(json.dig(:error, :message)).to eq("There is no bus on Mon 9 Nov. Pick a school day with a bus")
      expect(absences).to be_empty # all or nothing
      mark(%w[2027-03-15])
      expect(json.dig(:error, :message)).to eq("Pick a day within the next 120 days")
      mark(%w[2026-11-04], trip: "pm")
      expect(json.dig(:error, :message)).to eq("Ethan has no drop-off bus")
      mark(%w[2026-11-04], reason: "cca")
      expect(json.dig(:error, :message)).to eq("Choose Sick, Away or Other")
      mark([])
      expect(json.dig(:error, :message)).to eq("Pick at least one day")

      mark(%w[2026-11-04 2026-11-05])
      id4, id5 = absences.map(&:id)
      travel_to Time.zone.local(2026, 11, 3, 20, 0)
      token = app_token(mobile: "9188 2045")
      api(api_v1_convoy_app_school_absences_path, token:)
      expect(json[:data][:upcoming].pluck(:locked, :can_remove)).to eq([ [ true, false ], [ false, true ] ])
      expect(json[:data][:days].find { it[:date] == "2026-11-06" }[:state]).to eq("open")
      mark(%w[2026-11-04], token:, reason: "away")
      expect(json.dig(:error, :message)).to eq("Changes for Wed 4 Nov closed at 8:00\u00a0PM on Tue 3 Nov. Call the bus attendant")
      delete api_v1_convoy_app_school_absence_path(id4), headers: app_as(token)
      expect(response).to have_http_status(:unprocessable_content)
      delete api_v1_convoy_app_school_absence_path(id5), headers: app_as(token)
      expect(json[:data][:message]).to eq("Removed. Bus resumes Thu 5 Nov")
      expect(absences.map(&:id)).to eq([ id4 ])
    end

    it "keeps each Family to its own children" do
      mark(%w[2026-11-04])
      id = absences.first.id
      delete api_v1_convoy_app_school_absence_path(id), headers: app_as(lim[1])
      expect(response).to have_http_status(:not_found)
      mark(%w[2026-11-04], token: lim[1])
      expect(response).to have_http_status(:not_found)
      api(api_v1_convoy_app_school_absences_path, token: lim[1], dependant_id: ethan.id)
      expect(response).to have_http_status(:not_found)
      api(api_v1_convoy_app_school_absences_path, token: lim[1])
      expect(json.dig(:data, :child, :name)).to eq("Kara Lim")
      expect(json.dig(:data, :upcoming)).to eq([])
    end
  end

  describe "School Calendar" do
    it "shows the school's holidays, public holidays and changed times, and Coming Up with when the bus resumes" do
      api(calendar_api_v1_convoy_app_school_path)
      d = json[:data]
      expect(d[:schools]).to eq([ { id: f[:school].id, name: "St. Stephen's School", company: { id: company.id, name: "SimpleDrive", mark: "SD" } } ])
      expect(d[:school]).to include(name: "St. Stephen's School", year: "2026")
      expect(d[:days].pluck(:date, :kind, :label, :sub, :bus)).to include(
        [ "2026-11-09", "school_holiday", "Mid-term Break", "School holiday", "No bus" ],
        [ "2026-11-11", "public_holiday", "Sample Day", "Public holiday", "No bus" ],
        [ "2026-11-13", "changed", "Early Dismissal", "School ends 11:40\u00a0AM", "The afternoon bus leaves earlier" ],
        [ "2026-11-20", "school_holiday", "School Holidays", "Between terms", "No bus" ]
      )
      expect(d[:days].pluck(:date)).not_to include("2026-11-07", "2026-11-04")
      up = d[:coming_up]
      expect(up.first).to include(from: "2026-11-09", to: "2026-11-10", title: "Mid-term Break | Nov", range: "9 Nov to 10 Nov 2026", bus: "No bus", resumes_on: "2026-11-12")
      expect(up.find { it[:label] == "School Holidays" }).to include(from: "2026-11-20", to: "2027-01-01", resumes_on: "2027-01-04",
                                                                      bus: "No bus. Service resumes Mon 4 Jan 2027")
      expect(d[:note]).to start_with("From the school's calendar, kept by SimpleDrive.")

      api(calendar_api_v1_convoy_app_school_path, month: "2027-01")
      expect(json.dig(:data, :days).first).to include(date: "2027-01-01", label: "School Holidays")
      api(calendar_api_v1_convoy_app_school_path, school_id: 0)
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "Contact and Report an Issue" do
    it "shows the office and today's crew, then saves a report with a code and a photo" do
      api(contact_api_v1_convoy_app_school_path)
      d = json[:data]
      expect(d[:companies]).to eq([ { id: company.id, name: "SimpleDrive", mark: "SD", phone: "+65 6333 1234", hours: "Mon to Fri, 06:00 to 19:00",
                                      text: "For anything about today's trip, call the office. The crew is reached through SimpleDrive while driving." } ])
      expect(d[:crew]).to eq([ { role: "Bus Attendant", name: "Mdm Rosnah", phone: "+65 9111 2233", relief: false, session: "am", plate: "SBA3546K",
                                 label: "SBA3546K | morning", children: [ "Ethan" ] } ])
      expect(d[:form][:children]).to eq([ { dependant_id: ethan.id, name: "Ethan Tan", company_id: company.id } ])
      expect(d[:form][:categories].size).to eq(7)

      send_report = ->(**p) { post issues_api_v1_convoy_app_school_path, params: { dependant_id: ethan.id, trip: "am", category: "late", details: "Came 20 min late" }.merge(p), headers: app_as(rachel[1]) }
      send_report.(details: " ")
      expect(json.dig(:error, :message)).to eq("Add a few details so the transport company knows what happened")
      send_report.(category: "")
      expect(json.dig(:error, :message)).to eq("Choose what happened")
      send_report.(dependant_id: kara.id)
      expect(json.dig(:error, :message)).to eq("Choose a child who rides the school bus")

      send_report.(photo:)
      expect(response).to have_http_status(:created)
      expect(json[:data]).to include(message: "Report sent to SimpleDrive", reply: "SimpleDrive replies within 1 working day. You will find the reply under Alerts.")
      expect(json.dig(:data, :report)).to include(code: "IS-0001", child_name: "Ethan Tan", trip_label: "Pick-up", category_label: "Bus was late", photo: true)
      send_report.(trip: "other", category: "lost_item", details: "Left a water bottle")
      expect(json.dig(:data, :report, :code)).to eq("IS-0002")

      r = within_tenant(company) { AppIssueReport.find_by!(code: "IS-0001") }
      expect(r).to have_attributes(school_id: f[:school].id, household_id: home.id, dependant_id: ethan.id, rid: "E-1", reported_by_name: "Rachel Tan")
      expect(r.photo).to be_present
      line = rachel[0].notifications.order(:id).first
      expect(line).to have_attributes(kind: "issue_reported", title: "Issue reported | IS-0001", body: "Bus was late | Ethan Tan | Pick-up. SimpleDrive replies within 1 working day.")
      expect(line.read_at).to be_present
      expect(david[0].notifications).to be_empty

      api(contact_api_v1_convoy_app_school_path)
      expect(json.dig(:data, :recent).pluck(:code)).to eq(%w[IS-0002 IS-0001])
      api(contact_api_v1_convoy_app_school_path, token: lim[1])
      expect(json.dig(:data, :recent)).to eq([])
    end
  end

  describe "Stop Photos" do
    let!(:req) { within_tenant(company) { StopPhotos.ask(f[:point], audience: "parents", user: nil, max: 4) } }

    def send_photos(files, arrows: nil, token: rachel[1])
      post photos_api_v1_convoy_app_school_stop_photo_path(req), params: { photos: files, arrows: }.compact, headers: app_as(token)
    end

    it "asks the Family at the child's stop, sends photos with arrows for review, and waits for the company's check" do
      api(api_v1_convoy_app_school_stop_photos_path)
      ask = json[:data].sole
      expect(ask).to include(id: req.id, stop: { name: "Blk 412 Bedok North" }, children: [ "Ethan" ], title: "SimpleDrive asks for your help",
                             sub: "SimpleDrive asks families at Blk 412 Bedok North", max_photos: 3, can_send: true, sent: nil)
      expect(ask[:brief][:tips].size).to eq(4)
      travel_to Time.zone.local(2026, 11, 4, 6, 40)
      api(live_api_v1_convoy_app_school_path, token: app_token(mobile: "9188 2045"))
      expect(json.dig(:data, :bus, :my_stop, :photo_request, :id)).to eq(req.id)

      send_photos([])
      expect(json.dig(:error, :message)).to eq("Add at least one photo")
      send_photos([ photo ] * 4)
      expect(json.dig(:error, :message)).to eq("You can send up to 3 photos at a time. Remove some and send again")
      send_photos([ photo, photo ], arrows: [ { x: 0.5, y: 0.7 }, nil ].to_json, token: david[1])
      expect(response).to have_http_status(:created)
      expect(json.dig(:data, :message)).to eq("Thank you. 2 photos sent to SimpleDrive")
      expect(json.dig(:data, :ask)).to include(can_send: false, max_photos: 2)
      expect(json.dig(:data, :ask, :sent)).to include(count: 2, text: "Thank you. 2 photos sent to SimpleDrive to review before they show here")
      subs = within_tenant(company) { req.submissions.reload.to_a }
      expect(subs.map { [ it.status, it.role, it.source, it.submitted_by_name, it.app_account_id, it.batch_index, it.batch_size ] })
        .to eq([ [ "pending", "parent", "app", "David Tan", david[0].id, 1, 2 ], [ "pending", "parent", "app", "David Tan", david[0].id, 2, 2 ] ])
      expect(subs.first.annotations).to eq([ { "x1" => 0.5, "y1" => 0.52, "x2" => 0.5, "y2" => 0.7, "color" => "#FF3D17" } ])
      expect(subs.second.annotations).to be_nil

      send_photos([ photo ])
      expect(json.dig(:error, :message)).to eq("Your photos are waiting for SimpleDrive's check. You can send more once they are checked")

      # After the company's check the Family may send again; the request's max closes it.
      within_tenant(company) do
        req.submissions.each { StopPhotos.reject(it) }
        req.update!(max_submissions: 3)
      end
      send_photos([ photo, photo, photo ], arrows: "[]")
      expect(json.dig(:data, :message)).to eq("Thank you. 3 photos sent to SimpleDrive")
      expect(within_tenant(company) { req.reload.status }).to eq("closed")
      api(api_v1_convoy_app_school_stop_photos_path)
      expect(json[:data].sole).to include(can_send: false, sent: include(count: 3))
    end

    it "shows nothing for another stop, another child's parent request, or another Family" do
      within_tenant(company) do
        req.update!(audience: "parent", school_rider: f[:kara])
        StopPhotos.ask(f[:other_point], audience: "both", user: nil)
      end
      api(api_v1_convoy_app_school_stop_photos_path)
      expect(json[:data]).to eq([])
      send_photos([ photo ])
      expect(response).to have_http_status(:not_found)
      api(api_v1_convoy_app_school_stop_photos_path, token: lim[1]) # Kara's stop is the other one
      expect(json[:data].pluck(:id)).to eq([ within_tenant(company) { StopPhotoRequest.where(stop_point: f[:other_point]).sole.id } ])

      within_tenant(company) { req.update!(audience: "parent", school_rider: f[:ethan]) }
      api(api_v1_convoy_app_school_stop_photos_path)
      expect(json[:data].pluck(:id)).to eq([ req.id ])
    end
  end
end
