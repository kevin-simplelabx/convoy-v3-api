require "rails_helper"

# Convoy App child mode read side (WIP D3a, design D4): the next leg (morning until the bus reaches school, then the
# afternoon, then the next bus day), status from the Phase 8 ETA, bus + crew + today's change, Coming up, After school,
# My Stops, Account, the bell (7 days) and its writers + push (switches, quiet time). Only the child's own bus.
RSpec.describe "Convoy App child Home, My Stops, Account, notifications" do
  include_context "convoy app child mode"

  describe "Home" do
    it "shows the morning bus before school: time, where, route label, bus, crew, After school, help line; nothing about others" do
      token
      travel_to Time.zone.local(2026, 11, 3, 6, 0)
      d = home_data
      expect(d[:child]).to include(first_name: "Ethan", school_name: "St. Stephen's School", level: "P4")
      leg = d[:leg]
      expect(leg).to include(session: "am", label: "Morning bus", day: "Today", time: "07:20", time_label: "Pick-up", route_label: "AM 1",
                             where: "At Blk 412 Bedok North, to St. Stephen's School", change: nil, not_required: nil)
      expect(leg[:status]).to eq(key: "scheduled", text: "Pick-up at 7:20\u00a0AM", minutes: 80, late_minutes: 0)
      expect(leg[:bus]).to include(plate: "SBA3546K", description: "40-seater | 40 seats | Yutong ZK6107")
      expect(leg[:crew]).to eq([ { role: "Driver", name: nil, photo: nil, covering_today: false },
                                 { role: "Bus Attendant", name: "Mdm Siti", photo: nil, covering_today: false } ])
      expect(leg[:watch_live]).to eq(open: false, text: "The live map opens 10 minutes before the bus reaches your stop.")
      expect(d[:after_school]).to include(title: "After school: bus leaves at 1:50\u00a0PM", sub: "Home around 2:30\u00a0PM | SBA3546K", not_required: false, date: "2026-11-03")
      expect(d.dig(:after_school, :ask)).to include(open: true, asked: nil)
      expect(d[:coming_up]).to be_nil
      expect(d[:help]).to eq("Need help? Tell your bus attendant or your teacher. They can call Rachel and David.")
      expect(response.body).not_to include("Kara", "K-9", "Chai Chee", "Blk 22", "+6591112222", "9188")
    end

    it "counts down with the live ETA, adds the delay, and opens Watch Live at 10 minutes" do
      token
      drive!(late: 6)
      travel_to Time.zone.local(2026, 11, 3, 7, 10)
      leg = home_data[:leg]
      expect(leg[:status]).to eq(key: "on_the_way", text: "Bus on the way | about 16 min | running 6 min late", minutes: 16, late_minutes: 6)
      expect(leg).to include(time: "07:26", time_label: "Pick-up | usually 7:20\u00a0AM")

      travel_to Time.zone.local(2026, 11, 3, 7, 17)
      leg = home_data[:leg]
      expect(leg[:status]).to include(key: "near", text: "The bus is 9 min away. Get ready! | running 6 min late")
      expect(leg[:watch_live]).to eq(open: true, text: "The bus is close. Watch it coming on the map.")
    end

    it "moves to the afternoon once the bus reaches school, then to the next bus day after the afternoon run" do
      token
      travel_to Time.zone.local(2026, 11, 3, 7, 45) # no driver End yet: the morning ends by the clock
      expect(home_data[:leg]).to include(session: "pm", label: "Afternoon bus", time: "13:50", time_label: "Bus leaves school",
                                         where: "From St. Stephen's School, home to Blk 412 Bedok North around 2:30\u00a0PM")
      expect(json.dig(:data, :after_school)).to be_nil

      travel_to Time.zone.local(2026, 11, 3, 7, 35)
      set_run(occ, ended_at: Time.current) # the driver's End at the school
      expect(home_data.dig(:leg, :session)).to eq("pm")

      set_run(occ(f[:pm_route]), started_at: Time.zone.local(2026, 11, 3, 13, 50))
      travel_to Time.zone.local(2026, 11, 3, 14, 0)
      expect(home_data.dig(:leg, :status, :key)).to eq("on_board")

      travel_to Time.zone.local(2026, 11, 3, 14, 45)
      leg = home_data[:leg]
      expect(leg).to include(session: "am", day: "Tomorrow", date: "2026-11-04")
      expect(leg[:status]).to include(key: "scheduled", text: "Tomorrow | pick-up at 7:20\u00a0AM", minutes: nil)
    end

    it "says No bus for you when a parent set Bus Not Required, and hides it from After school too" do
      within_tenant(company) { SchoolRiderAbsence.create!(school: f[:school], rid: "E-1", date: day, trip: "both", reason: "sick") }
      token
      travel_to Time.zone.local(2026, 11, 3, 6, 0)
      d = home_data
      expect(d[:leg][:status]).to eq(key: "not_required", text: "No bus for you this morning", minutes: nil, late_minutes: 0)
      expect(d[:leg][:not_required]).to eq(text: "Your parent told the bus you are not riding this morning. Ask your parent if this is not right.")
      expect(d[:leg][:watch_live]).to eq(open: false, text: nil)
      expect(d[:after_school]).to include(not_required: true)
      expect(d[:coming_up]).to be_nil
    end

    it "shows today's different bus and a relief driver as covering today" do
      set_run(occ, vehicle_id: f[:spare].id)
      token
      travel_to Time.zone.local(2026, 11, 3, 6, 0)
      expect(home_data.dig(:leg, :change)).to eq(text: "Today a different bus: look for PC7475L, not SBA3546K. Same route, same driver.")
      expect(json.dig(:data, :leg, :bus, :plate)).to eq("PC7475L")

      set_run(occ, vehicle_id: f[:bus].id, driver_id: f[:keith].id, original_driver_id: f[:adha].id)
      leg = home_data[:leg]
      expect(leg[:change]).to eq(text: "Today a relief driver, Keith, is driving your bus instead of Adha.")
      expect(leg[:crew].first).to include(role: "Driver", name: "Keith", covering_today: true)
    end

    it "shows Coming up for a changed afternoon bus, and for tomorrow morning after school" do
      set_run(occ(f[:pm_route]), vehicle_id: f[:spare].id)
      token
      travel_to Time.zone.local(2026, 11, 3, 6, 0)
      expect(home_data[:coming_up]).to include(when: "This afternoon", kind: "bus", title: "You will take a different bus", big: "PC7475L",
                                               sub: "Instead of SBA3546K. Same PM 1 and driver.", session: "pm")

      set_run(occ(f[:route], day + 1), driver_id: f[:keith].id, original_driver_id: f[:adha].id)
      travel_to Time.zone.local(2026, 11, 3, 9, 0)
      expect(home_data[:coming_up]).to include(when: "Tomorrow morning", kind: "driver", big: "Keith",
                                               sub: "Instead of Adha. Same bus SBA3546K, same route.")
    end

    it "is child-token only: a parent token or no token gets 401" do
      get api_v1_convoy_app_child_home_path, headers: app_as(rachel[1])
      expect(response).to have_http_status(:unauthorized)
      get api_v1_convoy_app_child_home_path
      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe "My Stops" do
    it "lists the home stop and the school bus bay with times, never another child's stop" do
      within_tenant(company) do
        stop = Stop.create!(name: "Blk 412 Bedok North", code: "BDSZ05-0001", subzone_code: "BDSZ05")
        point = stop.all_points.create!(suffix: "A", lat: 1.3236, lng: 103.93, sizes: %w[L], description: "At the sheltered bay beside the letterboxes",
                                        street_view_url: "https://maps.google.com/?sv=412")
        f[:stops][2].update!(stop_point: point)
      end
      child_get(api_v1_convoy_app_child_stops_path)
      stops = json.dig(:data, :stops)
      expect(stops.first).to include(kind: "home", label: "Home stop", name: "Blk 412 Bedok North", where_to_wait: "At the sheltered bay beside the letterboxes",
                                     street_view_url: "https://maps.google.com/?sv=412", photos: [], lat: 1.3236,
                                     times: [ { label: "Morning | get on", value: "7:20\u00a0AM" }, { label: "Afternoon | get off", value: "about 2:30\u00a0PM" } ])
      expect(stops.last).to include(kind: "school", name: "Gate 2 bus bay", where_to_wait: "Under the canopy by Gate 2", lat: 1.3138,
                                    times: [ { label: "Morning | get off", value: "about 7:40\u00a0AM" }, { label: "After school | get on", value: "1:50\u00a0PM" } ])
      expect(json.dig(:data, :footer)).to start_with("Stop changed?")
      expect(response.body).not_to include("Chai Chee", "Tampines", "Kara")
    end
  end

  describe "Account" do
    it "lists the parents who can sign the child out, who signed in, the switches and quiet time" do
      child_get(api_v1_convoy_app_child_account_path)
      d = json[:data]
      expect(d[:family].map { it.slice(:name, :relationship, :signed_you_in) }).to eq([ { name: "Rachel Tan", relationship: "Mother", signed_you_in: true },
                                                                                       { name: "David Tan", relationship: "Father", signed_you_in: false } ])
      expect(d[:signed_in]).to include(device: "iPhone 13", text: "Rachel signed you in on this phone. Rachel and David can sign you out, from their Convoy app.")
      expect(d[:notifications]).to eq(notify_near: true, notify_changes: true)
      expect(d[:quiet_time]).to eq(from: "21:00", to: "06:35", text: "Quiet time 9:00\u00a0PM to 6:35\u00a0AM | Pop-ups still show, with no sound.")
      expect(d[:time_format]).to eq("12")
      expect(response.body).not_to include("9188", "9177", "Mei Ling", "Bedok North Ave")

      patch api_v1_convoy_app_child_account_path, params: { notify_near: false }, headers: as_child, as: :json
      expect(json.dig(:data, :notifications)).to eq(notify_near: false, notify_changes: true)
      patch api_v1_convoy_app_child_account_path, params: { notify_changes: "maybe" }, headers: as_child, as: :json
      expect(response).to have_http_status(:unprocessable_content)
    end
  end

  describe "notifications" do
    before do
      put api_v1_convoy_app_child_push_token_path, params: { push_token: "child-fcm" }, headers: as_child, as: :json
      expect(response).to have_http_status(:no_content) # rubocop:disable RSpec/ExpectInHook -- every example needs the token saved
    end

    it "writes late and near from the run sweep once each, pushes them, and the bell keeps 7 days" do
      drive!(late: 6)
      travel_to Time.zone.local(2026, 11, 3, 7, 10)
      sweep
      sweep
      expect(bell.map { [ it.kind, it.title, it.body ] }).to eq([ [ "late", "Your bus is running 6 min late", "New pick-up time about 7:26\u00a0AM." ] ])
      travel_to Time.zone.local(2026, 11, 3, 7, 17)
      sweep
      expect(bell.last).to have_attributes(kind: "near", title: "Your bus is 9 min away", target: "watch_live",
                                           body: "Get ready at Blk 412 Bedok North. Look for Route AM 1, SBA3546K.")
      perform_enqueued_jobs
      expect(fake_push.sent.select { it[:token] == "child-fcm" }.map { it[:title] }).to eq([ "Your bus is running 6 min late", "Your bus is 9 min away" ])
      expect(fake_push.sent.select { it[:token] == "child-fcm" }).to all(satisfy { !it.key?(:silent) })
      expect(AppNotification.where(kind: %w[school_late school_near]).count).to eq(6) # the 3 Family adults still get theirs

      bell.first.update_columns(created_at: 8.days.ago) # rubocop:disable Rails/SkipsModelValidations
      child_get(api_v1_convoy_app_child_notifications_path)
      expect(json[:data].map { it[:kind] }).to eq([ "near" ])
      expect(json[:meta]).to include(unread: 1, kept_text: "Notifications are kept for 7 days.")
      post read_all_api_v1_convoy_app_child_notifications_path, headers: as_child
      expect(json[:data]).to eq(updated: 1, unread: 0)
    end

    it "pushes a change today without sound in quiet time, and not when Bus Changes is off" do
      set_run(occ, vehicle_id: f[:spare].id)
      travel_to Time.zone.local(2026, 11, 3, 6, 21)
      sweep
      expect(bell.sole).to have_attributes(kind: "change_today", title: "Bus change today",
                                           body: "Today a different bus: look for PC7475L, not SBA3546K. Same route, same driver.")
      perform_enqueued_jobs
      expect(fake_push.sent.find { it[:token] == "child-fcm" }).to include(title: "Bus change today", silent: true)

      fake_push.sent.clear
      patch api_v1_convoy_app_child_account_path, params: { notify_changes: false }, headers: as_child, as: :json
      set_run(occ, vehicle_id: f[:bus].id, driver_id: f[:keith].id, original_driver_id: f[:adha].id)
      sweep
      perform_enqueued_jobs
      expect(bell.last.kind).to eq("change_today")
      expect(fake_push.sent.select { it[:token] == "child-fcm" }).to eq([])
    end

    it "writes Coming up for a changed next leg and a school notice, never to a child who is not signed in" do
      set_run(occ(f[:pm_route]), vehicle_id: f[:spare].id)
      travel_to Time.zone.local(2026, 11, 3, 6, 0)
      within_tenant(company) do
        Notice.create!(audience: "school", school: f[:school], audiences: %w[kids], channels: %w[banner], message: "Heavy rain tomorrow morning.",
                       starts_at: Time.current, ends_at: 1.day.from_now)
        # Parents only (V5-B3): not on the child's bell.
        Notice.create!(audience: "school", school: f[:school], audiences: %w[parents], channels: %w[banner], message: "Bills are out.",
                       starts_at: Time.current, ends_at: 1.day.from_now)
      end
      sweep
      sweep
      expect(bell.map { [ it.kind, it.title ] }).to contain_exactly([ "coming_up", "Coming up: this afternoon" ], [ "notice", "Notice from SimpleDrive" ])
      expect(bell.find_by(kind: "coming_up").body).to eq("You will take a different bus: PC7475L. Instead of SBA3546K. Same PM 1 and driver.")

      within_tenant(company) { ChildSession.where(dependant: ethan).destroy_all }
      ChildNotification.delete_all
      travel_to Time.zone.local(2026, 11, 3, 6, 5)
      sweep
      expect(ChildNotification.count).to eq(0)
    end

    it "keeps a session's token only once and drops it on DELETE" do
      delete api_v1_convoy_app_child_push_token_path, headers: as_child
      expect(response).to have_http_status(:no_content)
      expect(ChildSession.find_by(dependant: ethan).push_token).to be_nil
    end
  end
end
