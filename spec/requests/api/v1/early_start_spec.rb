require "rails_helper"

# Start Trip Early (V3 I1, I2, G3): the swipe window opens 60 min before Point 1; earlier needs early: true (no approval, not for
# disposals) and the run records early_min / late_min. Ops Control shows an Info "early" hit (no alarm, until 10 min after the
# first pick-up, Acknowledge, Alert Log) and the bell's Trips section lists it, unseen per user until the bell is opened.
RSpec.describe "Start Trip Early" do
  let(:company) { create(:company, name: "SimpleDrive") }
  let(:day) { Date.new(2026, 11, 3) }
  let!(:f) do
    within_tenant(company) do
      kumar = create(:driver, name: "Ong Chee Keong", phone: "+6591234567")
      bus = create(:vehicle, plate: "SBA7754E")
      bus.driver_schedules.create!(driver: kumar, starts_on: Date.new(2026, 10, 1))
      trip = create(:trip, title: "Field Trip", start_time: "08:05", end_time: "10:00", starts_on: day)
      mk = lambda do |kind, n, hour: 8, minute: 5, ends: 10|
        TripOccurrence.create!(trip:, client: trip.client, date: day, start_time: (hour * 60) + minute, end_time: 600, kind:, trip_label: "TID00020#{n}",
                               starts_at: day.in_time_zone.change(hour:, min: minute), ends_at: day.in_time_zone.change(hour: ends), run_key: "r#{n}",
                               slot_no: n, vehicle: bus, driver: kumar)
      end
      { kumar:, bus:, trip:, run: mk.("ad_hoc", 1), other: mk.("ad_hoc", 2, hour: 12, minute: 0, ends: 13), disposal: mk.("disposal", 3, hour: 14, minute: 0, ends: 18) }
    end
  end

  def act(token, occ, action, **params)
    params = { client_id: SecureRandom.uuid, at: Time.current.iso8601 }.merge(params)
    post public_send(:"#{action}_api_v1_driver_app_run_path", occ.id), params:, headers: as(token), as: :json
    json
  end

  def error = json.dig(:error, :code)
  def finish(occ) = within_tenant(company) { TripOccurrence.where(id: occ.id, date: occ.date).update_all(status: "completed", ended_at: Time.current) }
  def reload(occ) = within_tenant(company) { TripOccurrence.find_by!(id: occ.id, date: occ.date) }

  describe "the driver's start" do
    let(:token) { driver_token("91234567") }

    it "needs early: true before the swipe window and records how early" do
      travel_to Time.zone.local(2026, 11, 3, 6, 50)
      act(token, f[:run], :start)
      expect(error).to eq("too_early")
      act(token, f[:run], :start, early: false)
      expect(error).to eq("too_early")
      expect(reload(f[:run]).started_at).to be_nil

      act(token, f[:run], :start, early: true)
      expect(response).to have_http_status(:ok), json.inspect
      expect(json[:data]).to include(status: "on_the_way", early_min: 75, late_min: nil)
      expect(reload(f[:run])).to have_attributes(early_min: 75, late_min: nil)
    end

    it "ignores the flag inside the window and records a normal early start" do
      travel_to Time.zone.local(2026, 11, 3, 7, 55)
      act(token, f[:run], :start, early: true)
      expect(reload(f[:run])).to have_attributes(early_min: 10, late_min: nil)
    end

    it "records the minutes late after Point 1's planned time" do
      travel_to Time.zone.local(2026, 11, 3, 8, 40)
      act(token, f[:run], :start)
      expect(reload(f[:run])).to have_attributes(early_min: nil, late_min: 35)
    end

    it "is not offered for a disposal" do
      travel_to Time.zone.local(2026, 11, 3, 11, 0)
      act(token, f[:disposal], :start, early: true)
      expect([ response.status, error ]).to eq([ 422, "early_not_offered" ])
      act(token, f[:disposal], :start)
      expect(error).to eq("too_early")
      travel_to Time.zone.local(2026, 11, 3, 13, 30)
      act(token, f[:disposal], :start)
      expect(reload(f[:disposal])).to have_attributes(early_min: nil, late_min: nil)
    end

    it "is listed on the run and in Trip History" do
      travel_to Time.zone.local(2026, 11, 3, 6, 50)
      act(token, f[:run], :start, early: true)
      get api_v1_driver_app_runs_path, params: { date: day.iso8601 }, headers: as(token)
      expect(response).to have_http_status(:ok), json.inspect
      expect(json[:data].find { it[:id] == f[:run].id }).to include(early_min: 75, late_min: nil)
      finish(f[:run])
      sign_in_as(create(:user, :admin, company:))
      get api_v1_trip_history_run_path(f[:run].id)
      expect(json[:data]).to include(early_min: 75, late_min: nil)
    end
  end

  describe "Ops Control and the bell" do
    let(:duty) { create(:user, company:, name: "Nur Aisyah", permissions: %w[vehicles]) }

    before do
      travel_to Time.zone.local(2026, 11, 3, 6, 50)
      act(driver_token("91234567"), f[:run], :start, early: true)
      sign_in_as(duty)
    end

    def row = json.dig(:data, :rows).find { it[:id] == f[:run].id }

    it "shows an Info line that is not an alarm, with Acknowledge, until 10 min after the first pick-up" do
      get api_v1_ops_control_path, params: { tab: "all" }
      expect(row[:alerts]).to match([ a_hash_including(kind: "early", severity: 0, acknowledged_at: nil,
                                                       message: "Started early: 75 min before first pick-up (Start Trip Early). No action needed") ])
      expect(row).to include(severity: 0, early_min: 75, can_acknowledge: true)
      expect(json.dig(:data, :counts)).to include(needs_action: 0)
      expect(json.dig(:data, :kpis)).to include(action_now: 0, at_risk: 0, unacknowledged: 0)
      expect(json.dig(:data, :banner)).to include(count: 0)
      expect(json.dig(:meta, :rules)).to include(early_shown_minutes: 10)

      post api_v1_ops_control_acknowledge_path(f[:run].id)
      expect(json[:data]).to include(acknowledged: 1, by: "Nur Aisyah")
      get api_v1_ops_control_path, params: { tab: "all" }
      expect(row).to include(can_acknowledge: false, acknowledged: a_hash_including(by: "Nur Aisyah"))

      travel_to Time.zone.local(2026, 11, 3, 8, 14)
      get api_v1_ops_control_path, params: { tab: "all" }
      expect(row[:alerts].map { it[:kind] }).to include("early")
      travel_to Time.zone.local(2026, 11, 3, 8, 16)
      get api_v1_ops_control_path, params: { tab: "all" }
      expect(row&.dig(:alerts).to_a.map { it[:kind] }).not_to include("early")
    end

    it "is on the board from its start even when the first pick-up is over 2 hours ahead" do
      travel_to Time.zone.local(2026, 11, 3, 9, 50)
      finish(f[:run]) # the first run is over: one trip on the road at a time
      act(driver_token("91234567"), f[:other], :start, early: true)
      sign_in_as(duty)
      get api_v1_ops_control_path, params: { tab: "all" }
      other = json.dig(:data, :rows).find { it[:id] == f[:other].id }
      expect(other[:alerts].map { it[:kind] }).to eq(%w[early])
      expect(other[:early_min]).to eq(130)
      expect(json.dig(:data, :kpis, :next_2_hours)).to eq(0)
    end

    it "is in the Alert Log" do
      get api_v1_ops_control_path
      get api_v1_ops_control_log_path
      expect(json[:data]).to include(a_hash_including(kind: "early", severity: 0, status: "open", plate: "SBA7754E"))
    end

    it "does not raise the alert for a normal start inside the window" do
      travel_to Time.zone.local(2026, 11, 3, 11, 30)
      act(driver_token("91234567"), f[:other], :start)
      sign_in_as(duty)
      get api_v1_ops_control_path, params: { tab: "all" }
      expect(json.dig(:data, :rows).find { it[:id] == f[:other].id }[:alerts].map { it[:kind] }).not_to include("early")
    end

    it "lists the early start in the bell's Trips section, unseen per user until the bell is opened" do
      get api_v1_trip_notifications_path
      expect(json[:meta]).to include(unseen_count: 1, seen_at: nil)
      expect(json[:data].first).to include(
        kind: "trip_started_early", message: "SBA7754E | Field Trip", detail: "Ong Chee Keong. Started 1h 15m early. First pick-up 8:05\u00a0AM. No action needed",
        early_min: 75, unseen: true, occurrence_id: f[:run].id
      )

      patch seen_api_v1_trip_notifications_path
      get api_v1_trip_notifications_path
      expect(json[:meta]).to include(unseen_count: 0)
      expect(json[:data].first).to include(unseen: false)

      sign_in_as(create(:user, company:, name: "Other Duty", permissions: %w[plans]))
      get api_v1_trip_notifications_path
      expect(json[:meta]).to include(unseen_count: 1)
    end

    it "is closed to a user without Ops Control access" do
      sign_in_as(create(:user, company:, permissions: []))
      get api_v1_trip_notifications_path
      expect(response).to have_http_status(:forbidden)
    end
  end
end
