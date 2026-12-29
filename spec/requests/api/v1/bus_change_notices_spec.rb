require "rails_helper"

# V4-E1: Bus Change Notices. The rule on a Scheduler move (auto under 1 hour, ask 1 hour – 7 days, opt beyond), the notice
# written with the move, delivery (driver bell, Convoy App alert to riders), the job, the page (filters, Send many, Don't
# Send, read-only Convoy Admin), the bell and no double alert. Today is Monday 16/11/2026 05:00 in the company's time zone.
RSpec.describe "Bus change notices" do
  let(:today) { Date.new(2026, 11, 16) }
  let(:thursday) { today + 3 }
  let(:company) { create(:company, name: "SimpleDrive") }

  let!(:f) do
    within_tenant(company) do
      client = create(:client, name: "Google Asia Pacific", live_domains: %w[google.com])
      type = create(:vehicle_type, seats: 23)
      bus1 = create(:vehicle, plate: "PC8841T")
      spare = create(:vehicle, plate: "PD5126A")
      other = create(:vehicle, plate: "PD4472H")
      driver = create(:driver, name: "Daniel Wong")
      spare.driver_schedules.create!(driver:, starts_on: today - 30)
      admin = create(:user, :admin, company:)
      trip = Trips::Save.call(trip: Trip.new, user: admin, attributes: {
        kind: "corporate_shuttle", client_id: client.id, title: "MBC Campus Shuttle", route_label: "F", starts_on: "2026-11-02", days: [ 1, 2, 3, 4, 5 ],
        end_mode: "never", vehicles_count: 1, price_by: "all", price_basis: "trip", trip_value: 1,
        stops_attributes: [
          { position: 0, name: "Labrador Park MRT", use: "pu", lat: 1.2722, lng: 103.8026 },
          { position: 1, name: "Alexandra Road", use: "both", lat: 1.2779, lng: 103.8009 },
          { position: 2, name: "Mapletree Business City", use: "do", lat: 1.2747, lng: 103.7993 }
        ],
        vehicle_requirements_attributes: [ { vehicle_type_id: type.id, count: 1 } ],
        runs_attributes: [ { direction: 1, position: 0, times: %w[07:30 07:40 07:55], slots_attributes: [ { slot_no: 1, vehicle_id: bus1.id } ] } ],
        price_table: [ { row: "all", col: "all", amount: 50 } ]
      }).trip
      { client:, type:, bus1:, spare:, other:, driver:, admin:, trip:, am: trip.runs.first, alexandra: trip.stops.find { it.name == "Alexandra Road" } }
    end
  end

  before do
    travel_to Time.zone.local(2026, 11, 16, 5, 0)
    sign_in_as(f[:admin])
  end

  def run_on(date, trip = f[:trip]) = within_tenant(company) { TripOccurrence.find_by!(trip_id: trip.id, date:, part: 1) }

  def preview(occ, vehicle = f[:spare])
    get "/api/v1/occurrences/#{occ.id}/move_preview", params: { vehicle_id: vehicle.id }
    expect(response).to have_http_status(:ok), json.inspect
    json.dig(:data, :notice)
  end

  def move(occ, vehicle = f[:spare], **params)
    post "/api/v1/occurrences/#{occ.id}/move", params: { vehicle_id: vehicle&.id, scope: "one", lock_version: occ.reload.lock_version, **params }, as: :json
    expect(response).to have_http_status(:ok), json.inspect
    json.dig(:meta, :notice)
  end

  def notices = within_tenant(company) { BusChangeNotice.order(:id).to_a }

  # A staff rider of the client whose usual shuttle is this route (Alert Settings default: on, the usual timing, Mon–Fri).
  def rider(mobile: "9188 2045", email: "rachel@google.com")
    account, token = app_user(mobile:)
    app_add_identity(token, kind: "email", value: email, tag: "work")
    link = ActsAsTenant.without_tenant { ClientRider.find_by!(app_account_id: account.id, company_id: company.id) }
    post "/api/v1/app/organisations/shuttle/#{link.id}/accept", headers: app_as(token), as: :json
    put "/api/v1/app/shuttles/#{link.id}/usual", params: { trip_id: f[:trip].id, run_id: f[:am].line_id, stop_id: f[:alexandra].line_id }, headers: app_as(token), as: :json
    expect(response).to have_http_status(:ok), json.inspect
    sign_in_as(f[:admin]) # the app sign-in replaced the office token
    account
  end

  describe "the rule" do
    it "is soon under 1 hour, ask from 1 hour to 7 days, opt beyond (to the start of the first changed run)" do
      expect(BusChangeNotices.rule(59 / 60.0)).to eq("soon")
      expect(BusChangeNotices.rule(1)).to eq("ask")
      expect(BusChangeNotices.rule(168)).to eq("ask")
      expect(BusChangeNotices.rule(168 + (1 / 60.0))).to eq("opt")
      expect(BusChangeNotices.rule(nil)).to eq("none")

      occ = run_on(today + 9) # Wed 25/11 07:30
      starts = occ.starts_at
      { 59.minutes => "soon", 1.hour => "ask", 7.days => "ask", 7.days + 1.minute => "opt" }.each do |before, window|
        travel_to starts - before
        expect(preview(occ)).to include(window:, audience: %w[driver riders client], audience_text: "Driver, riders and client"), before.inspect
      end
    end

    it "shows the auto send time and both messages in the preview" do
      n = preview(run_on(thursday))
      expect(n).to include(window: "ask", no_fixed_bus: false)
      expect(n[:auto_send_at].to_time).to eq(run_on(thursday).starts_at - 1.hour)
      expect(n[:messages]).to eq(one: "MBC Campus Shuttle on #{company.format_date(thursday)} 7:30\u00a0AM: now on PD5126A (was PC8841T). Changed in the Scheduler",
                                 later: "MBC Campus Shuttle from #{company.format_date(thursday)} 7:30\u00a0AM: now on PD5126A (was PC8841T). Changed in the Scheduler")
    end

    it "has no notice for a one-off trip, a drop on the same bus, Unassigned, or a School Run with No Fixed Bus riders" do
      one_off = within_tenant(company) do
        Trips::Save.call(trip: Trip.new, user: f[:admin], attributes: {
          kind: "ad_hoc", client_id: f[:client].id, starts_on: thursday.iso8601, end_mode: "none", start_time: "10:00", end_time: "11:00", pax: 5,
          stops_attributes: [ { position: 0, name: "A", use: "pu" }, { position: 1, name: "B", use: "do" } ],
          vehicle_requirements_attributes: [ { vehicle_type_id: f[:type].id, count: 1 } ], vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: f[:bus1].id } ]
        }).trip
      end
      occ = run_on(thursday, one_off)
      expect(preview(occ)).to eq(window: "none")
      expect(move(occ)).to be_nil
      expect(preview(run_on(thursday), f[:bus1])).to eq(window: "none")
      expect(move(run_on(thursday), nil)).to be_nil
      expect(notices).to be_empty

      within_tenant(company) { f[:trip].update_columns(no_fixed_bus: true) } # rubocop:disable Rails/SkipsModelValidations
      expect(preview(run_on(today + 4))).to include(audience: %w[driver client])
    end
  end

  describe "a move" do
    it "Send Now: tells the driver (bell + push) and the riders (Convoy App alert), records the client" do
      account = rider
      n = move(run_on(thursday), notice: "send_now")
      expect(n).to include(status: "sent", scope: "one", audience: %w[driver riders client], drivers_told: 1, accounts_told: 1, decided_by_name: f[:admin].name)

      line = within_tenant(company) { DriverNotification.find_by!(driver_id: f[:driver].id, kind: "run_changed", text_key: "bus_changes") }
      expect(line.body).to eq("MBC Campus Shuttle on Thu 19 Nov, 7:30\u00a0AM: now on PD5126A (was PC8841T).")
      alert = AppNotification.find_by!(app_account_id: account.id, kind: "bus_change_notice")
      expect(alert).to have_attributes(title: "Bus change: PD5126A", target: "shuttle_route", trip_id: f[:trip].id,
                                       body: "On #{company.format_date(thursday)}, the 7:30\u00a0AM MBC Campus Shuttle shuttle runs on PD5126A instead of PC8841T.")
    end

    it "Keep Pending: nothing is told until the job sends it 1 hour before the first changed run (auto)" do
      account = rider
      expect(move(run_on(thursday), notice: "keep_pending")).to include(status: "pending", sent_at: nil)
      starts = run_on(thursday).starts_at

      travel_to starts - 61.minutes
      expect(BusChangeNoticesJob.perform_now).to eq(0)
      travel_to starts - 60.minutes
      expect(BusChangeNoticesJob.perform_now).to eq(1)
      expect(notices.last).to have_attributes(status: "auto", decided_by: nil, accounts_told: 1)
      expect(BusChangeNoticesJob.perform_now).to eq(0)
      expect(AppNotification.where(app_account_id: account.id, kind: "bus_change_notice").count).to eq(1)
    end

    it "Don't Send keeps the record as not_sent; under 1 hour it is sent; beyond 7 days only with Notify Now" do
      expect(move(run_on(thursday), notice: "dont_send")).to include(status: "not_sent", decided_by_name: f[:admin].name)

      travel_to run_on(thursday + 1).starts_at - 30.minutes
      expect(move(run_on(thursday + 1))).to include(status: "sent", decided_by_name: f[:admin].name)

      travel_to Time.zone.local(2026, 11, 16, 5, 0)
      far = run_on(today + 15)
      expect(move(far)).to be_nil
      expect(move(far, f[:other], notify_now: true)).to include(status: "sent")
      expect(notices.map(&:status)).to eq(%w[not_sent sent sent])
    end

    it "refuses an unknown choice" do
      post "/api/v1/occurrences/#{run_on(thursday).id}/move", params: { vehicle_id: f[:spare].id, scope: "one", notice: "send" }, as: :json
      expect(response).to have_http_status(:unprocessable_content)
      expect(notices).to be_empty
    end

    it "does not tell the driver again when the move was made in the Drive tabs window (Sync told them)" do
      n = move(run_on(today + 1), notice: "send_now")
      expect(n).to include(status: "sent", drivers_told: 0)
      expect(within_tenant(company) { DriverNotification.where(driver_id: f[:driver].id).pluck(:kind) }).to eq(%w[run_assigned])
    end

    it "closes a pending notice when its runs move again, and makes none when they go back to the bus it started from (Undo)" do
      move(run_on(thursday), notice: "keep_pending")
      move(run_on(thursday), f[:other], notice: "keep_pending")
      expect(notices.map { [ it.status, it.closed_reason ] }).to eq([ %w[not_sent changed_again], [ "pending", nil ] ])
      travel_to run_on(thursday).starts_at - 50.minutes
      BusChangeNoticesJob.perform_now
      expect(notices.last.status).to eq("auto")

      travel_to Time.zone.local(2026, 11, 16, 5, 0)
      move(run_on(thursday + 1), notice: "keep_pending")
      expect(move(run_on(thursday + 1), f[:bus1])).to be_nil # Undo
      expect(notices.last).to have_attributes(status: "not_sent", closed_reason: "moved_back")
    end

    it "closes a pending notice at send time when the run is no longer on the new bus" do
      move(run_on(thursday), notice: "keep_pending")
      within_tenant(company) { Occurrences::Edit.new(run_on(thursday), f[:admin]).reset_vehicle! }
      travel_to run_on(thursday).starts_at - 50.minutes
      expect(BusChangeNoticesJob.perform_now).to eq(0)
      expect(notices.last).to have_attributes(status: "not_sent", closed_reason: "changed_again", drivers_told: 0)
    end
  end

  describe "Send Later" do
    def at(hour, min = 0) = Time.zone.local(2026, 11, 16, hour, min)

    def post_delay(ids, send_at) = post("/api/v1/bus_change_notices/delay", params: { ids:, send_at: send_at&.iso8601 }, as: :json)

    it "takes the next full hour 15 minutes or more away, never later than 1 hour before the trip" do
      expect(BusChangeNotices.send_later(at(10, 40))).to eq(at(11))
      expect(BusChangeNotices.send_later(at(10, 45))).to eq(at(11))
      expect(BusChangeNotices.send_later(at(10, 50))).to eq(at(12))
      expect(BusChangeNotices.send_later(at(10, 40), at(12))).to eq(at(11))
      expect(BusChangeNotices.send_later(at(10, 40), at(11, 59))).to be_nil
      expect(BusChangeNotices.send_hours(at(10, 40), at(14))).to eq([ at(11), at(12), at(13) ])
      expect(BusChangeNotices.send_hours(at(10, 40), at(10, 40) + 30.days).size).to eq((14 * 24) + 1)
    end

    it "is the default: previewed, stored as send_at and sent at that hour as By Admin" do
      account = rider
      occ = run_on(thursday)
      shown = preview(occ)
      expect(shown[:send_later_default].to_time).to eq(at(6))
      expect(shown[:send_hours].first.to_time).to eq(at(6))
      expect(shown[:send_hours].last.to_time).to eq(occ.starts_at.beginning_of_hour - 1.hour)

      n = move(occ)
      expect(n).to include(status: "pending", auto_send_at: nil, can_send: true)
      expect(n[:send_at].to_time).to eq(at(6))

      get "/api/v1/trip_notifications"
      expect(json[:data].find { it[:kind] == "bus_change_pending" }[:detail]).to include("Goes out #{company.format_date(today)} 6:00\u00a0AM")

      travel_to at(5, 59)
      expect(BusChangeNoticesJob.perform_now).to eq(0)
      travel_to at(6)
      expect(BusChangeNoticesJob.perform_now).to eq(1)
      expect(notices.last).to have_attributes(status: "sent", decided_by_id: f[:admin].id, accounts_told: 1)
      expect(AppNotification.where(app_account_id: account.id, kind: "bus_change_notice").count).to eq(1)
    end

    it "takes a picked hour and refuses one off the hour, past, or too close to the trip" do
      occ = run_on(thursday)
      [ at(6, 30), at(5), occ.starts_at.beginning_of_hour ].each do |bad|
        post "/api/v1/occurrences/#{occ.id}/move",
             params: { vehicle_id: f[:spare].id, scope: "one", notice: "send_later", send_at: bad.iso8601, lock_version: occ.reload.lock_version }, as: :json
        expect(response).to have_http_status(:unprocessable_content), bad.to_s
      end
      expect(notices).to be_empty
      expect(move(occ, notice: "send_later", send_at: at(9).iso8601)[:send_at].to_time).to eq(at(9))
    end

    it "under 1 hour offers only Send Now or Don't Send" do
      travel_to run_on(thursday).starts_at - 45.minutes
      occ = run_on(thursday)
      expect(preview(occ)).to include(window: "soon", send_hours: [], send_later_default: nil)
      %w[keep_pending send_later].each do |choice|
        post "/api/v1/occurrences/#{occ.id}/move", params: { vehicle_id: f[:spare].id, scope: "one", notice: choice, lock_version: occ.reload.lock_version }, as: :json
        expect(response).to have_http_status(:unprocessable_content), choice
      end
      expect(move(occ, notice: "dont_send")).to include(status: "not_sent", can_send: true)
    end

    it "keeps the first bus while nobody was told, and makes nothing when the runs end up back on it" do
      move(run_on(thursday))
      second = move(run_on(thursday), f[:other])
      expect(second[:from_vehicle]).to include(plate: "PC8841T")
      expect(second[:message]).to include("now on PD4472H (was PC8841T)")

      expect(move(run_on(thursday), f[:bus1])).to be_nil
      expect(notices.map { [ it.status, it.closed_reason ] }).to eq([ %w[not_sent changed_again], %w[not_sent moved_back] ])
    end

    it "sends one message per person for everything that goes out together" do
      account = rider
      [ thursday + 1, thursday ].each { move(run_on(it)) }
      travel_to at(6)

      expect { expect(BusChangeNoticesJob.perform_now).to eq(2) }.to have_enqueued_job(PushJob).twice
      line = within_tenant(company) { DriverNotification.where(driver_id: f[:driver].id, kind: "run_changed").sole }
      expect(line).to have_attributes(title: "2 bus changes", occurrence_date: thursday)
      expect(line.body.lines.size).to eq(2)
      alert = AppNotification.where(app_account_id: account.id, kind: "bus_change_notice").sole
      expect(alert).to have_attributes(title: "2 bus changes", occurrence_date: thursday)
      expect(notices.map { [ it.drivers_told, it.accounts_told ] }).to eq([ [ 1, 1 ], [ 1, 1 ] ])
    end

    it "carries on with the other companies when one fails" do
      move(run_on(thursday))
      travel_to at(6)
      allow(BusChangeNotices::Deliver).to receive(:call).and_raise(ActiveRecord::StatementInvalid, "boom")
      allow(Rails.error).to receive(:report)
      expect(BusChangeNoticesJob.perform_now).to eq(0)
      expect(Rails.error).to have_received(:report).once
      expect(notices.last).to be_pending
    end

    it "Delay To moves the ticked ones, checking the earliest trip; Keep Pending clears the hour" do
      move(run_on(thursday))
      move(run_on(thursday + 1), notice: "dont_send")
      ids = notices.map(&:id)

      post_delay(ids, run_on(thursday).starts_at.beginning_of_hour)
      expect(response).to have_http_status(:unprocessable_content)

      post_delay(ids, at(12))
      expect(json[:meta]).to eq(delayed_count: 2, skipped: [])
      expect(notices.map { [ it.status, it.send_at ] }).to eq([ [ "pending", at(12) ] ] * 2)

      post_delay(ids, nil)
      expect(notices.map(&:send_at)).to eq([ nil, nil ])

      travel_to run_on(thursday).starts_at - 30.minutes
      post_delay(ids.first(1), nil)
      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig(:error, :message)).to include("only Send Now")
    end

    it "sends a Not Sent one until its trip starts, never one Convoy closed" do
      move(run_on(thursday), notice: "dont_send")
      move(run_on(thursday + 1))
      move(run_on(thursday + 1), f[:bus1])
      kept, closed = notices

      get "/api/v1/bus_change_notices", params: { tab: "not_sent" }
      expect(json[:data].pluck(:id, :can_send)).to eq([ [ kept.id, true ], [ closed.id, false ] ])

      post "/api/v1/bus_change_notices/send", params: { ids: [ kept.id, closed.id ] }, as: :json
      expect(json[:meta]).to eq(sent_count: 1, skipped: [ closed.id ])
      get "/api/v1/bus_change_notices", params: { tab: "sent", sent_by: "admin" }
      expect(json[:data].pluck(:id)).to eq([ kept.id ])
      get "/api/v1/bus_change_notices", params: { tab: "sent", sent_by: "automatic" }
      expect(json[:data]).to eq([])
    end
  end

  describe "no double alert" do
    it "skips the 1-hour Convoy App bus change alert for a run covered by a sent notice, not for one without" do
      account = rider
      move(run_on(today + 1), notice: "send_now")
      travel_to Time.zone.local(2026, 11, 17, 6, 45)
      ConvoyApp::Shuttles::Alerts.call
      kinds = AppNotification.where(app_account_id: account.id).pluck(:kind)
      expect(kinds).to include("bus_change_notice")
      expect(kinds).not_to include("shuttle_bus_change")

      move(run_on(today + 2), notice: "dont_send") # Wed: Don't Send, so the 1-hour alert still goes
      travel_to Time.zone.local(2026, 11, 18, 6, 45)
      ConvoyApp::Shuttles::Alerts.call
      expect(AppNotification.where(app_account_id: account.id, kind: "shuttle_bus_change").count).to eq(1)
    end
  end

  describe "the page" do
    before do
      move(run_on(thursday), notice: "keep_pending")
      move(run_on(thursday + 1), notice: "keep_pending")
      move(run_on(today + 2), notice: "send_now")
    end

    it "lists To Send by default, soonest first, with counts, filters and search" do
      get "/api/v1/bus_change_notices"
      expect(json[:data].pluck(:first_run_at).map(&:to_time)).to eq([ run_on(thursday).starts_at, run_on(thursday + 1).starts_at ])
      expect(json[:meta]).to include(tab: "to_send", sent_by: nil, pending_total: 2, can_act: true, counts: { to_send: 2, sent: 1, not_sent: 0, all: 3 })
      expect(json[:data].first).to include(to_vehicle: { id: f[:spare].id, plate: "PD5126A" }, trip_kind: "corporate_shuttle", urgent: false)

      get "/api/v1/bus_change_notices", params: { tab: "all", window: "next_2_days" }
      expect(json[:meta][:count]).to eq(0)
      get "/api/v1/bus_change_notices", params: { tab: "all", window: "next_7_days", source: "scheduler", q: "riders" }
      expect(json[:meta][:count]).to eq(3)
      get "/api/v1/bus_change_notices", params: { tab: "sent", q: "campus" }
      expect(json[:meta][:count]).to eq(1)
      get "/api/v1/bus_change_notices", params: { source: "plan" }
      expect(json[:meta][:count]).to eq(0)
      expect(json[:meta][:total]).to eq(3) # no filter applies
    end

    it "sends many at once (skipping ones not pending) and Don't Send records the decision" do
      ids = notices.map(&:id)
      post "/api/v1/bus_change_notices/send", params: { ids: ids.first(2) + [ ids.last ] }, as: :json
      expect(response).to have_http_status(:ok)
      expect(json[:meta]).to eq(sent_count: 2, skipped: [ ids.last ])
      expect(notices.map(&:status)).to eq(%w[sent sent sent])

      move(run_on(today + 4), f[:other], notice: "keep_pending")
      post "/api/v1/bus_change_notices/#{notices.last.id}/drop"
      expect(json[:data]).to include(status: "not_sent", decided_by: { id: f[:admin].id, name: f[:admin].name })
      post "/api/v1/bus_change_notices/#{notices.last.id}/drop"
      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig(:error, :code)).to eq("not_pending")
    end

    it "is read-only for a Convoy Admin" do
      sign_in_as(create(:user, :convoy_admin))
      patch api_v1_session_path, params: { company_id: company.id }, as: :json
      get "/api/v1/bus_change_notices"
      expect(response).to have_http_status(:ok)
      expect(json[:meta]).to include(can_act: false, pending_total: 2)
      post "/api/v1/bus_change_notices/send", params: { ids: notices.map(&:id) }, as: :json
      expect(response).to have_http_status(:forbidden)
      post "/api/v1/bus_change_notices/#{notices.first.id}/drop"
      expect(response).to have_http_status(:forbidden)
    end

    it "shows Bus Changes to Tell and Sent automatically in the bell" do
      travel_to run_on(thursday).starts_at - 59.minutes
      BusChangeNoticesJob.perform_now
      get "/api/v1/trip_notifications"
      kinds = json[:data].map { [ it[:kind], it[:bus_change_notice_id] ] }
      expect(kinds).to contain_exactly([ "bus_change_auto", notices.first.id ], [ "bus_change_pending", notices.second.id ])
      expect(json[:meta]).to include(bus_changes_pending: 1, unseen_count: 2)
      pending = json[:data].find { it[:kind] == "bus_change_pending" }
      expect(pending[:message]).to eq("Bus Changes to Tell | MBC Campus Shuttle")
      expect(pending[:detail]).to include("Tell: driver, riders and client", "Convoy sends it by itself at 6:30\u00a0AM")
    end

    it "leaves out every notice of a deleted trip (list, counts, badge, bell)" do
      delete api_v1_trip_path(f[:trip])
      expect(response).to have_http_status(:no_content)
      get "/api/v1/bus_change_notices", params: { tab: "all" }
      expect(json[:data]).to eq([])
      expect(json[:meta]).to include(pending_total: 0, total: 0, counts: { to_send: 0, sent: 0, not_sent: 0, all: 0 })
      get "/api/v1/trip_notifications"
      expect(json[:meta]).to include(bus_changes_pending: 0)
      expect(json[:data].pluck(:kind)).not_to include("bus_change_pending", "bus_change_auto")
    end
  end
end
