require "rails_helper"

# Convoy App child actions (WIP D3b) and the Driver app pass scan (B10): Ask My Parent (morning only, parent alert as the
# HTML; the parent may then set that afternoon's Bus Not Required until the bus leaves school (Q17 = a), the driver is told,
# "said OK" when the entry appears), Watch Live (opens 10 minutes before
# the bus reaches the child's stop; only the child's stop and the bus), and the rotating boarding pass checked by the
# server when the attendant scans it (the open tab decides; nothing saved until Confirm; off-point records flagged).
RSpec.describe "Convoy App child actions and the boarding pass scan" do
  include_context "convoy app child mode"

  def ask(reason = "unwell")
    post api_v1_convoy_app_child_skip_request_path, params: { reason: }, headers: as_child, as: :json
  end

  def live
    child_get(api_v1_convoy_app_child_live_path)
    expect(response).to have_http_status(:ok), response.body.truncate(600)
    json[:data]
  end

  def bus_not_required(trip: "pm", by: nil)
    within_tenant(company) do
      f[:school].rider_absences.create!(rid: "E-1", date: day, trip:, reason: "sick", reported_by: by ? "Rachel Tan" : "Office", app_account: by)
    end
  end

  def parent_sets_today(trip: "pm")
    post api_v1_convoy_app_school_absences_path, params: { absence: { dependant_id: ethan.id, dates: [ day.iso8601 ], trip:, reason: "sick" } },
                                                 headers: app_as(rachel[1]), as: :json
  end

  describe "Ask My Parent" do
    it "asks once in the morning, alerts the parents as the HTML, and says OK when Bus Not Required appears" do
      token
      travel_to Time.zone.local(2026, 11, 3, 6, 0)
      ask("other")
      expect(response).to have_http_status(:created), json.inspect
      ask # once a day
      expect([ response.status, json.dig(:error, :code) ]).to eq([ 422, "already_asked" ])

      card = home_data.dig(:after_school, :ask)
      expect(card).to include(open: false, asked: hash_including(reason: "other", answered: false,
                                                                 text: "You asked Rachel and David: not taking the afternoon bus (something else). They decide and tell the bus."))
      alerts = AppNotification.where(kind: "child_skip_request")
      expect(alerts.pluck(:app_account_id)).to contain_exactly(rachel[0].id, david[0].id) # not Grandma
      expect(alerts.first).to have_attributes(title: "Ethan asked to skip the afternoon bus today", target: "bus_not_required", target_id: ethan.id,
                                              body: "Reason: Something else. To confirm, set Bus Not Required for Ethan this afternoon " \
                                                    "(before the bus leaves school at 1:50\u00a0PM).")

      bus_not_required # the office, after the parent's call
      expect(bell.last).to have_attributes(kind: "parent_ok", title: "Your parent said OK", target: "home",
                                           body: "No afternoon bus for you today. The bus company has been told.")
      expect(ChildSkipRequest.last).to have_attributes(answered_at: be_present, school_rider_absence_id: be_present)
      expect(home_data.dig(:after_school, :ask, :asked, :text)).to eq("Your parent said OK: no afternoon bus for you today. The bus company has been told.")
    end

    it "names the parent who set it, refuses a bad reason, after the morning, and when the afternoon is already off" do
      token
      travel_to Time.zone.local(2026, 11, 3, 6, 0)
      ask("bored")
      expect(response).to have_http_status(:unprocessable_content)
      ask
      bus_not_required(by: rachel[0])
      expect(bell.last).to have_attributes(title: "Rachel said OK", body: "No afternoon bus for you today. Rachel told the bus.")

      ChildSkipRequest.delete_all
      ask
      expect([ response.status, json.dig(:error, :code) ]).to eq([ 422, "not_required" ])

      within_tenant(company) { SchoolRiderAbsence.delete_all }
      travel_to Time.zone.local(2026, 11, 3, 9, 0) # the morning bus is at school: the afternoon leg is shown
      ask
      expect([ response.status, json.dig(:error, :code) ]).to eq([ 422, "closed" ])
    end
  end

  describe "the parent's answer (Bus Not Required today, Q17 = a)" do
    it "opens today's afternoon only after the child asked, tells the driver, keeps this morning's entry, and closes when the bus leaves" do
      token
      travel_to Time.zone.local(2026, 11, 3, 6, 0)
      parent_sets_today # no ask yet: the 20:00 cut-off holds
      expect([ response.status, json.dig(:error, :message) ]).to eq([ 422, "For today, call the bus attendant" ])

      within_tenant(company) { f[:school].rider_absences.create!(rid: "E-1", date: day, trip: "am", reason: "sick", reported_by: "Office") }
      ask
      expect(response).to have_http_status(:created), json.inspect # a morning-only entry does not block the afternoon
      set_run(occ(f[:pm_route]), driver_id: f[:adha].id)

      get api_v1_convoy_app_school_absences_path, params: { dependant_id: ethan.id }, headers: app_as(rachel[1])
      expect(json.dig(:data, :today_open)).to include(trips: [ "pm" ], until: "13:50")
      expect(json.dig(:data, :days).find { it[:date] == day.iso8601 }).to include(state: "today_open")

      parent_sets_today(trip: "both")
      expect([ response.status, json.dig(:error, :message) ]).to eq([ 422, "For today, only Ethan's afternoon bus (Drop-off) can be set" ])
      parent_sets_today
      expect(response).to have_http_status(:created), json.inspect
      expect(within_tenant(company) { SchoolRiderAbsence.find_by!(rid: "E-1", date: day) }).to have_attributes(trip: "both", app_account_id: rachel[0].id)
      expect(bell.last).to have_attributes(kind: "parent_ok", title: "Rachel said OK", body: "No afternoon bus for you today. Rachel told the bus.")
      expect(home_data.dig(:after_school, :ask, :asked, :text)).to eq("Rachel said OK: no afternoon bus for you today. Rachel told the bus.")
      note = within_tenant(company) { DriverNotification.find_by!(driver_id: f[:adha].id, kind: "run_changed") }
      expect(note).to have_attributes(title: "Passenger change", occurrence_id: occ(f[:pm_route]).id)
      expect(note.body).to start_with("Ethan Tan does not need the bus on ")

      parent_sets_today # answered: closed again
      expect(response).to have_http_status(:unprocessable_content)
      today = within_tenant(company) { SchoolRiderAbsence.find_by!(rid: "E-1", date: day) }
      delete api_v1_convoy_app_school_absence_path(today.id), headers: app_as(rachel[1]) # removing today stays closed
      expect([ response.status, json.dig(:error, :message) ]).to eq([ 422, "For today, call the bus attendant" ])
    end

    it "closes at the planned leaving time, or as soon as the driver starts the afternoon run" do
      token
      travel_to Time.zone.local(2026, 11, 3, 6, 0)
      ask
      set_run(occ(f[:pm_route]), started_at: Time.zone.local(2026, 11, 3, 13, 40))
      travel_to Time.zone.local(2026, 11, 3, 13, 45)
      parent_sets_today
      expect([ response.status, json.dig(:error, :message) ]).to eq([ 422, "For today, call the bus attendant" ])

      set_run(occ(f[:pm_route]), started_at: nil)
      parent_sets_today
      expect(response).to have_http_status(:created), json.inspect
      within_tenant(company) { SchoolRiderAbsence.delete_all }
      ChildSkipRequest.update_all(answered_at: nil) # rubocop:disable Rails/SkipsModelValidations
      travel_to Time.zone.local(2026, 11, 3, 13, 50)
      parent_sets_today
      expect(response).to have_http_status(:unprocessable_content)
    end
  end

  describe "Watch Live" do
    it "stays closed until 10 minutes before the stop, then shows only the bus, the line to the child's stop and the ETA" do
      token
      travel_to Time.zone.local(2026, 11, 3, 6, 0)
      expect(live).to include(state: "closed", text: "The live map opens 10 minutes before the bus reaches your stop.", position: nil, path: nil, eta: nil)

      travel_to Time.zone.local(2026, 11, 3, 7, 12)
      drive!
      d = live
      expect(d).to include(state: "near", label: "Morning bus | Route AM 1", title: "Your Bus Is Coming", occurrence_id: occ.id,
                           stop: { name: "Blk 412 Bedok North", lat: 1.3236, lng: 103.93 }, look_for: hash_including(route_label: "AM 1", plate: "SBA3546K"))
      expect(d[:eta]).to eq(minutes: 8, minutes_text: "8 min", minutes_sub: "until the bus reaches your stop", stops_before: 0, arrives_at: "07:20",
                            stops_text: "Your stop is next | arrives about 7:20\u00a0AM", go_now: false) # Go to your stop now from 5 min
      expect(d[:position]).to include(lat: 1.329, lng: 103.926)
      expect(d[:path]).to eq([ [ 1.329, 103.926 ], [ 1.3236, 103.93 ] ])
      expect(response.body).not_to include("Chai Chee", "Blk 22", "Tampines", "Kara", "K-9")
      expect(ConvoyApp::Watch.child_live(ChildSession.find_by(dependant: ethan))).to eq(runs: [ occ.id ], positions: [ occ.id ])

      bus_not_required(trip: "am")
      expect(live).to include(state: "not_required", position: nil)
    end
  end

  describe "boarding pass scan (Driver app)" do
    let!(:kumar) { within_tenant(company) { create(:driver, name: "Kumar", phone: "+6591234567") } }
    let(:run) { occ }
    let(:pass) { ConvoyApp::ChildLogin::Pass.text(ChildSession.find_by!(dependant: ethan)) }

    def scan(code, mode, position)
      post scan_api_v1_driver_app_run_path(run.id), params: { code:, mode:, position: }, headers: as(@driver), as: :json
      expect(response).to have_http_status(:ok), json.inspect
      json[:data]
    end

    def drive(action, **params)
      post public_send(:"#{action}_api_v1_driver_app_run_path", run.id), params: { client_id: SecureRandom.uuid, at: Time.current.iso8601, **params },
                                                                          headers: as(@driver), as: :json
      expect(response).to have_http_status(:ok), json.inspect
      json[:data]
    end

    before do
      token
      set_run(run, driver_id: kumar.id)
      @driver = driver_token("91234567")
      travel_to Time.zone.local(2026, 11, 3, 6, 50)
    end

    it "answers by the open tab, saves nothing itself, and flags a child confirmed at another point" do
      expect(drive(:start)[:passengers].to_h { [ it[:id], it[:has_pass] ] }).to eq("E-1" => true, "K-9" => false)
      drive(:arrive, position: 0) # Blk 11 Chai Chee, Kara's stop

      expect(scan(pass, "alight", 0)).to include(result: "not_on_board", tone: "danger", set: nil,
                                                 text: "Ethan Tan | Not on board. Check with the bus crew before letting them go")
      expect(scan(pass, "board", 0)).to eq(result: "boarded_other_point", tone: "warning", set: "boarded", passenger_id: "E-1", name: "Ethan Tan",
                                           text: "Ethan Tan | Boarded here. Usually gets on at Point 3")
      expect(within_tenant(company) { run.passenger_marks.count }).to eq(0) # the sheet's Confirm saves it

      d = drive(:attendance, position: 0, marks: [ { id: "E-1", state: "boarded", method: "qr" } ])
      expect(d[:passengers].find { it[:id] == "E-1" }).to include(state: "boarded", board_method: "qr", board_position: 0, board_off_point: true)
      expect(AppNotification.find_by(kind: "school_boarded", app_account: rachel[0]).body).to eq("Boarded Bus SBA3546K at Blk 11 Chai Chee (not the usual stop).")
      expect(scan(pass, "board", 2)[:result]).to eq("already_on_board")

      expect(scan(pass, "alight", 3)[:text]).to eq("Ethan Tan | Got off here. Usually gets off at Point 5")
      expect(scan(pass, "alight", 4)).to include(result: "got_off", tone: "success", set: "alighted")
      history = within_tenant(company) { Occurrences::Passengers.stop_list(run) }
      ethan_row = history[:stops].flat_map { it[:students] }.find { it[:key] == "E-1" }
      expect(ethan_row[:off_point]).to eq(board: { at: "Point 1 | Blk 11 Chai Chee", usual: "Point 3 | Blk 412 Bedok North" })
    end

    it "refuses an old code, a code that is not a pass, a signed-out child's pass and a run without passes" do
      session = ChildSession.find_by!(dependant: ethan)
      old = ConvoyApp::ChildLogin::Pass.text(session, at: 2.minutes.ago)
      expect(scan(old, "board", 0)).to include(result: "old_code", text: "Old code. Ask the child to open the live pass in the Convoy app", passenger_id: nil)
      expect(scan("hello", "board", 0)).to include(result: "not_on_trip", text: "Not on this trip")
      code = pass
      within_tenant(company) { session.destroy! } # the parent signed Ethan out
      expect(scan(code, "board", 0)[:result]).to eq("not_on_trip")

      post scan_api_v1_driver_app_run_path(run.id), params: { code: "x", mode: "sideways", position: 0 }, headers: as(@driver), as: :json
      expect(response).to have_http_status(:unprocessable_content)
      post scan_api_v1_driver_app_run_path(run.id), params: { code: "x", mode: "board", position: 99 }, headers: as(@driver), as: :json
      expect(response).to have_http_status(:unprocessable_content)
    end
  end
end
