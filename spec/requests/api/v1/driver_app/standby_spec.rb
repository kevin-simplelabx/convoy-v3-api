require "rails_helper"

# Convoy Driver app › Standby (V2 27/11/2026, tasks B7 + B8): a separate standby area (Arrive at Standby Location, Go to
# Point 1, Skip Standby; Point 1 can't be arrived at, by hand or by the geofence, while it is open) and a standby at the
# first pick-up point (no standby step: the arrival at Point 1 is the report), as Trip History judges them.
RSpec.describe "Driver app standby" do
  let(:company) { create(:company, name: "SimpleDrive") }
  let!(:f) do
    within_tenant(company) do
      kumar = create(:driver, name: "Kumar", phone: "+6591234567")
      bus = create(:vehicle, plate: "PD3318K", seats: 23)
      bus.driver_schedules.create!(driver: kumar, starts_on: Date.new(2026, 10, 1))
      { kumar:, bus:, client: create(:client, name: "Google"), type: create(:vehicle_type) }
    end
  end
  let(:day) { Date.new(2026, 11, 3) }
  let(:point1) { [ 1.3331, 103.7422 ] }
  let(:bus_bay) { { location: "Jurong bus bay", lat: 1.3340, lng: 103.7420, minutes: 15, note: "Engine off" } } # ~100 m from Point 1
  let(:admin) { create(:user, :admin, company:) }

  before { travel_to Time.zone.local(2026, 11, 2, 6, 0) }

  def create_trip(standby)
    sign_in_as(admin)
    post api_v1_trips_path, params: { trip: {
      kind: "ad_hoc", client_id: f[:client].id, starts_on: day.iso8601, start_time: "08:00", end_time: "09:00", price: 100, trip_value: 1, pax: 12,
      stops_attributes: [ { position: 0, name: "Jurong East MRT", use: "pu", lat: point1[0], lng: point1[1] },
                          { position: 1, name: "Mapletree Business City", use: "do", lat: 1.2747, lng: 103.7996 } ],
      vehicle_requirements_attributes: [ { vehicle_type_id: f[:type].id, count: 1 } ],
      vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: f[:bus].id } ], standby_attributes: standby
    } }, as: :json
    expect(response).to have_http_status(:created), json.inspect
    within_tenant(company) { TripOccurrence.find_by!(trip_id: json.dig(:data, :id)) }
  end

  def act(token, occ, action, **params)
    post public_send(:"#{action}_api_v1_driver_app_run_path", occ.id), params: { client_id: SecureRandom.uuid, at: Time.current.iso8601, **params },
                                                                       headers: as(token), as: :json
    json
  end

  def error = json.dig(:error, :code)
  def at(h, m) = Time.zone.local(2026, 11, 3, h, m)

  # Trip History lists finished runs: the driver ends it (V8-A2: not the clock), then the job completes it.
  def history(occ)
    travel_to at(9, 30)
    within_tenant(company) { occ.reload.update_columns(ended_at: at(9, 0)) unless occ.ended_at } # rubocop:disable Rails/SkipsModelValidations
    OccurrenceCompleteJob.perform_now
    sign_in_as(admin)
    get api_v1_trip_history_run_path(occ.id)
    json[:data]
  end

  it "records a separate standby area: arrive, Go to Point 1, then Point 1; late to report shows in Trip History" do
    occ = create_trip(bus_bay)
    token = driver_token("91234567")

    travel_to at(7, 20)
    act(token, occ, :standby_arrive)
    expect(error).to eq("not_started")
    act(token, occ, :start)
    version = within_tenant(company) { occ.reload.lock_version }
    expect(json.dig(:data, :standby)).to include(same: false, at_first_point: false, location: "Jurong bus bay", minutes: 15, report_time: "07:45",
                                                 pickup_time: "08:00", note: "Engine off", lat: 1.334,
                                                 times: { arrived_at: nil, left_at: nil, skipped_at: nil })
    get api_v1_driver_app_runs_path, params: { date: day.iso8601 }, headers: as(token)
    expect(json[:data].first[:standby]).to include(location: "Jurong bus bay", report_time: "07:45", at_first_point: false)

    act(token, occ, :arrive, position: 0)
    expect([ error, json.dig(:error, :message) ]).to eq([ "standby_open", "Go to Point 1 from the standby area first, or skip it" ])
    within_tenant(company) do # the geofence never arrives Point 1 during standby
      expect(DriverApp::ConfirmArrival.call(occ: occ.reload, points: [ { at: Time.current, lat: point1[0], lng: point1[1], speed_kmh: 0 } ])).to be_nil
    end
    act(token, occ, :standby_leave)
    expect(error).to eq("standby_not_arrived")

    travel_to at(7, 48)
    act(token, occ, :standby_arrive)
    expect(json.dig(:data, :standby, :times, :arrived_at)).to be_present
    act(token, occ, :standby_skip)
    expect(error).to eq("standby_arrived")

    travel_to at(7, 55)
    act(token, occ, :standby_leave)
    expect(json.dig(:data, :standby, :times)).to include(left_at: be_present, skipped_at: nil)
    expect(within_tenant(company) { occ.reload.lock_version }).to eq(version) # driver bookkeeping: the drawer keeps its version
    act(token, occ, :standby_arrive)
    expect(error).to eq("standby_left")
    travel_to at(7, 58)
    act(token, occ, :arrive, position: 0)
    expect(json.dig(:data, :points, 0, :record, :arrived_at)).to be_present
    act(token, occ, :standby_skip)
    expect(error).to eq("standby_done")

    h = history(occ)
    expect(h[:standby]).to include(at_first_point: false, location: "Jurong bus bay", report_time: "07:45", reporting: { status: "late", minutes: 3 },
                                   skipped_at: nil)
    expect(h[:log].pluck(:text)).to include("PD3318K reported at the standby area, Jurong bus bay, 3 min after the reporting time")
    within_tenant(company) do
      expect(DriverAppAction.where(occurrence_id: occ.id).order(:id).pluck(:kind)).to eq(%w[start standby_arrive standby_leave arrive])
    end
  end

  it "skips a separate standby while heading there: Trip History shows Skipped, not late" do
    occ = create_trip(bus_bay)
    token = driver_token("91234567")
    travel_to at(7, 30)
    act(token, occ, :start)
    act(token, occ, :standby_skip)
    expect(json.dig(:data, :standby, :times)).to include(arrived_at: nil, skipped_at: be_present, left_at: be_present)
    act(token, occ, :arrive, position: 0)
    expect(json[:error]).to be_nil

    h = history(occ)
    expect(h[:standby]).to include(reporting: { status: "skipped", minutes: nil }, arrived_at: nil)
    expect(h[:log].pluck(:text)).to include("PD3318K skipped the standby area")
  end

  it "reports at the first pick-up point: no standby step, Point 1's arrival is judged apart from the pick-up" do
    occ = create_trip(same: true, minutes: 15, location: "ignored", note: "ignored")
    within_tenant(company) { expect(occ.trip.standby).to have_attributes(same: true, location: nil, note: nil) }
    token = driver_token("91234567")
    travel_to at(7, 30)
    act(token, occ, :start)
    expect(json.dig(:data, :standby)).to include(same: true, at_first_point: true, location: nil, report_time: "07:45", pickup_time: "08:00")
    act(token, occ, :standby_arrive)
    expect(error).to eq("no_standby")

    travel_to at(7, 49)
    act(token, occ, :arrive, position: 0)
    expect(json.dig(:data, :points, 0, :record, :arrived_at)).to be_present

    h = history(occ)
    expect(h[:standby]).to include(at_first_point: true, location: "Jurong East MRT", arrived_at: "07:49", report_time: "07:45",
                                   reporting: { status: "late", minutes: 4 }, pickup: { status: "on_time", minutes: 11 })
    expect(h[:log].pluck(:text)).to include("PD3318K reported at Jurong East MRT, 4 min after the reporting time")
  end

  it "treats a standby pin within 20 m of Point 1 as the first pick-up point" do
    occ = create_trip(location: "Jurong East MRT taxi stand", lat: point1[0] + 0.0001, lng: point1[1], minutes: 10) # ~11 m
    travel_to at(7, 30)
    token = driver_token("91234567")
    act(token, occ, :start)
    expect(json.dig(:data, :standby)).to include(same: false, at_first_point: true, location: "Jurong East MRT taxi stand", report_time: "07:50")
    act(token, occ, :arrive, position: 0)
    expect(json[:error]).to be_nil

    sign_in_as(admin)
    get api_v1_trip_path(occ.trip_id)
    expect(json.dig(:data, :standby)).to include(same: false, at_first_point: true)
  end
end
