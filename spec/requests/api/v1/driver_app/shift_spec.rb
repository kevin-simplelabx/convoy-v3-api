require "rails_helper"

# Convoy Driver app › On / Off Shift and GPS off (V2 24/11/2026, tasks B1–B3): one shift flag per driver (history kept, a
# trip puts the driver on shift and blocks going off), the GPS / reminder numbers in the config, no positions off shift,
# the latest on-shift place and the "still here" heartbeat, and Started Without GPS (the run, Ops Control, Trip History).
RSpec.describe "Driver app shift" do
  let(:company) { create(:company, name: "SimpleDrive") }
  let(:day) { Date.new(2026, 11, 3) }
  let!(:f) do
    within_tenant(company) do
      kumar = create(:driver, name: "Kumar", phone: "+6591234567")
      bus = create(:vehicle, plate: "PD3318K")
      bus.driver_schedules.create!(driver: kumar, starts_on: Date.new(2026, 10, 1))
      trip = create(:trip, start_time: "08:00", end_time: "09:00", starts_on: day)
      trip.stops.each_with_index { |s, i| s.update!(lat: i.zero? ? 1.3330 : 1.2743, lng: i.zero? ? 103.7424 : 103.7973) }
      occ = TripOccurrence.create!(trip:, client: trip.client, date: day, start_time: 480, end_time: 540, starts_at: day.in_time_zone.change(hour: 8),
                                   ends_at: day.in_time_zone.change(hour: 9), kind: "ad_hoc", trip_label: "TID000001", vehicle: bus, driver: kumar, run_key: "r")
      { kumar:, bus:, occ: }
    end
  end
  let(:occ) { f[:occ] }
  let(:account) { DriverAccount.find_by!(phone: "+6591234567") }
  let(:token) { driver_token("91234567") }

  before { travel_to Time.zone.local(2026, 11, 3, 7, 50) }

  def put_shift(token, on, **extra)
    put api_v1_driver_app_shift_path, params: { on:, **extra }, headers: as(token), as: :json
    json
  end

  def start(token, **extra)
    post start_api_v1_driver_app_run_path(occ.id), params: { client_id: SecureRandom.uuid, **extra }, headers: as(token), as: :json
    expect(response).to have_http_status(:ok), json.inspect
  end

  def send_points(token, *points)
    post api_v1_driver_app_positions_path, params: { points: }, headers: as(token), as: :json
    json
  end

  def point(at, lat, lng) = { at: at.iso8601, lat:, lng:, speed_kmh: 0, accuracy_m: 12 }

  it "puts the numbers in the config and the shift in the session (on by default)" do
    get api_v1_driver_app_config_path, headers: as(token)
    expect(json.dig(:data, :gps)).to include(warm_up_seconds: 60, idle_distance_filter_m: 100, idle_interval_seconds: 60, idle_radius_m: 200,
                                             idle_minutes: 30, network_fix_seconds: 900, heartbeat_seconds: 300)
    expect(json.dig(:data, :shift_reminder)).to eq(after_trip_minutes: 30, next_trip_hours: 5, gaps_minutes: [ 30, 30, 120, 240 ], mute_minutes: 120)
    get api_v1_driver_app_session_path, headers: as(token)
    expect(json.dig(:data, :shift)).to eq(on: true, since: nil)
  end

  it "switches on and off, keeps the history, ignores the same state and an older change" do
    t = Time.current
    expect(put_shift(token, false, at: t.iso8601)[:data]).to include(on: false)
    expect(put_shift(token, false, at: (t + 1.minute).iso8601)[:data]).to include(on: false)
    expect(put_shift(token, true, at: (t - 5.minutes).iso8601)[:data]).to include(on: false) # a replay from before
    expect(put_shift(token, true, at: (t + 2.minutes).iso8601)[:data]).to include(on: true)
    expect(account.reload.shifts.order(:id).pluck(:start_source, :end_source)).to eq([ [ nil, "manual" ], [ "manual", nil ] ]) # off first: no start
    get api_v1_driver_app_session_path, headers: as(token)
    expect(json.dig(:data, :shift)).to include(on: true)

    put api_v1_driver_app_shift_path, params: {}, headers: as(token), as: :json
    expect(response).to have_http_status(:bad_request).or have_http_status(:unprocessable_content)
  end

  it "puts the driver on shift when a trip starts and will not go off during it" do
    put_shift(token, false)
    start(token)
    expect(DriverApp::Shift.on?(account)).to be(true)
    expect(account.shifts.order(:id).pluck(:start_source, :end_source)).to eq([ [ nil, "manual" ], [ "trip_start", nil ] ])
    expect(account.shifts.open.first).to have_attributes(start_occurrence_id: occ.id, start_occurrence_date: day, start_company_id: company.id)

    put_shift(token, false)
    expect(response).to have_http_status(:unprocessable_content)
    expect(json.dig(:error, :code)).to eq("on_a_trip")
    expect(DriverApp::Shift.on?(account)).to be(true)

    post complete_api_v1_driver_app_run_path(occ.id), params: { client_id: SecureRandom.uuid }, headers: as(token), as: :json
    expect(put_shift(token, false)[:data]).to include(on: false)
  end

  it "stores no position off shift, keeps only the latest one on shift, and takes the still-here signal" do
    t = Time.current
    put_shift(token, false)
    expect(send_points(token, point(t, 1.31, 103.8))[:data]).to include(recorded: 0, shift: false)
    expect(DriverLocation.count).to eq(0)

    put_shift(token, true)
    expect(send_points(token, point(t - 1.minute, 1.31, 103.8), point(t, 1.32, 103.81))[:data]).to include(shift: true)
    expect(send_points(token, point(t - 10.minutes, 1.0, 103.0))[:data]).to include(shift: true)
    loc = DriverLocation.find_by!(driver_account: account)
    expect([ DriverLocation.count, loc.lat, loc.lng, loc.gps_signal ]).to eq([ 1, 1.32, 103.81, "good" ])

    travel 15.minutes
    post still_here_api_v1_driver_app_shift_path, params: { at: Time.current.iso8601 }, headers: as(token), as: :json
    expect(json[:data]).to eq(on: true)
    expect(loc.reload).to have_attributes(lat: 1.32, still_here_at: be_within(1.second).of(Time.current))

    put_shift(token, false)
    post still_here_api_v1_driver_app_shift_path, headers: as(token), as: :json
    expect(json[:data]).to eq(on: false)
  end

  it "marks a run started without GPS, raises the Ops Control alert and writes the Trip History line" do
    start(token, gps_off: true, at: (Time.current - 2.minutes).iso8601)
    expect(occ.reload.gps_off_at).to be_within(1.second).of(Time.current - 2.minutes)

    get api_v1_driver_app_runs_path, params: { date: day.iso8601 }, headers: as(token)
    expect(json[:data].first).to include(gps_off_at: be_present)

    sign_in_as(create(:user, company:, name: "Nur Aisyah", permissions: %w[vehicles]))
    get api_v1_ops_control_path
    row = json.dig(:data, :rows).find { it[:plate] == "PD3318K" }
    gps_off = row[:alerts].find { it[:kind] == "gps_off" }
    expect(gps_off).to include(severity: 2, message: "Started without GPS at 07:48")
    post api_v1_ops_control_acknowledge_path(occ)
    expect(json[:data]).to include(by: "Nur Aisyah")
    expect(within_tenant(company) { OpsAlert.where(kind: "gps_off").count }).to eq(1)

    travel_to Time.zone.local(2026, 11, 3, 9, 30)
    OccurrenceCompleteJob.perform_now
    get api_v1_trip_history_run_path(occ.id)
    expect(json.dig(:data, :gps_off_at)).to be_present
    expect(json.dig(:data, :log).map { it[:text] }).to include("Started without GPS at 07:48")
  end

  it "does not mark a run that started with GPS on" do
    start(token)
    expect(occ.reload.gps_off_at).to be_nil
  end

  it "marks a disposal started without GPS and puts the driver on shift" do
    within_tenant(company) do
      trip = create(:trip, kind: :disposal, hours: 4, start_time: "12:00", starts_on: day, title: "Team Day")
      @dispo = TripOccurrence.create!(trip:, client: trip.client, date: day, start_time: 720, end_time: 960, starts_at: day.in_time_zone.change(hour: 12),
                                      ends_at: day.in_time_zone.change(hour: 16), kind: "disposal", trip_label: "TID000100", vehicle: f[:bus],
                                      driver: f[:kumar], run_key: "d")
    end
    travel_to Time.zone.local(2026, 11, 3, 11, 30)
    put_shift(token, false)
    act = ->(action, **params) { post public_send(:"#{action}_api_v1_driver_app_run_path", @dispo.id), params: { client_id: SecureRandom.uuid, **params }, headers: as(token), as: :json }
    act.(:start)
    act.(:arrive, position: 0)
    act.(:disposal_start, start_odometer: 10_000, gps_off: true)
    expect(response).to have_http_status(:ok), json.inspect
    expect(@dispo.reload.gps_off_at).to be_present
    expect(account.shifts.open.first).to have_attributes(start_source: "trip_start", start_occurrence_id: @dispo.id) # Start came first
  end
end
