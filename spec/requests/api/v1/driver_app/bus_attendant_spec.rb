require "rails_helper"

# V8-D4 Convoy Driver: the bus attendant on a School Run. Card line, the attendant first in Point of Contact, Swipe to
# start from 60 min before the pick-up, Not Here → the office bell (gone when changed to On Board), the client's trip
# ends when the bus leaves the last point (Q17) while the run stays open, the drop-off after it, Trip History card + log.
RSpec.describe "Driver app bus attendant" do
  let(:company) { create(:company, name: "SimpleDrive") }
  let!(:f) do
    within_tenant(company) do
      kumar = create(:driver, name: "Kumar", phone: "+6591234567")
      bus = create(:vehicle, plate: "PD3318K", seats: 23)
      bus.driver_schedules.create!(driver: kumar, starts_on: Date.new(2026, 10, 1))
      { kumar:, bus:, client: create(:client, name: "Eastern Coaches", kind: :transport_company), type: create(:vehicle_type, seats: 13),
        cal: create(:calendar, kind: :school), siti: Attendant.create!(name: "Mdm Siti", phone: "+6591112222") }
    end
  end
  let(:admin) { create(:user, :admin, company:) }
  let(:day) { Date.new(2026, 11, 3) }

  before { travel_to Time.zone.local(2026, 11, 2, 6, 0) }

  def create_run(pickup_at: "else")
    sign_in_as(admin)
    post api_v1_trips_path, params: { trip: {
      kind: "school_run", direction: "to_school", client_id: f[:client].id, title: "Red Swastika AM 13", starts_on: day.iso8601, days: [ 2 ],
      end_mode: "never", calendar_id: f[:cal].id, price: 2100, price_basis: "month", start_time: "07:00", end_time: "07:40",
      vehicle_requirements_attributes: [ { vehicle_type_id: f[:type].id, count: 1 } ], vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: f[:bus].id } ],
      stops_attributes: [ { position: 0, name: "Blk 443A Bedok", use: "pu", scheduled_time: "07:00", lat: 1.33, lng: 103.93,
                            students_attributes: [ { name: "Lim Jia Hui", class_name: "P3" } ] },
                          { position: 1, name: "Red Swastika School", use: "do", scheduled_time: "07:40", lat: 1.329, lng: 103.937 } ],
      attendant_pickup_attributes: { attendant_id: f[:siti].id, at: pickup_at, name: "Blk 139 Tampines St 11", lat: 1.3459, lng: 103.9441, time: "06:20",
                                     notes_split: true, note: "Void deck", attendant_note: "Letterboxes" },
      attendant_dropoff_attributes: { attendant_id: f[:siti].id, at: "else", name: "Bedok MRT Exit A", lat: 1.324, lng: 103.93, notes_split: false }
    } }, as: :json
    expect(response).to have_http_status(:created), json.inspect
    within_tenant(company) { TripOccurrence.find_by!(trip_id: json.dig(:data, :id), date: day) }
  end

  def act(token, occ, action, client_id: SecureRandom.uuid, **params)
    post public_send(:"#{action}_api_v1_driver_app_run_path", occ.id), params: { client_id:, at: Time.current.iso8601, **params }, headers: as(token), as: :json
    json
  end

  def error = json.dig(:error, :code)
  def at(h, m) = Time.zone.local(2026, 11, 3, h, m)

  def bell
    sign_in_as(admin)
    get api_v1_trip_notifications_path
    json[:data].select { it[:kind] == "attendant_not_boarded" }
  end

  it "shows the attendant on the card and first in contacts, and opens Swipe to start 60 min before the pick-up" do
    occ = create_run
    token = driver_token("91234567")
    get api_v1_driver_app_runs_path, params: { date: day.iso8601 }, headers: as(token)
    card = json[:data].first
    expect(card).to include(attendant_line: "Pick up Mdm Siti 6:20\u00a0AM | Blk 139 Tampines St 11", start_opens_at: at(5, 20).as_json)
    get api_v1_driver_app_run_path(occ.id), headers: as(token)
    expect(json.dig(:data, :contacts, 0)).to include(role: "attendant", name: "Mdm Siti", phone: "+65 9111 2222")
    expect(json.dig(:data, :legs_before, 0)).to include(note: "Void deck", time: "06:20")

    travel_to at(5, 10)
    act(token, occ, :start)
    expect([ error, json.dig(:error, :message) ]).to eq([ "too_early", "You can start this trip from 5:20\u00a0AM" ])
    travel_to at(5, 25)
    act(token, occ, :start)
    expect(json[:error]).to be_nil
  end

  it "tells the office at once when the bus left without the attendant, and takes it back when they are on board" do
    occ = create_run(pickup_at: "stop")
    token = driver_token("91234567")
    travel_to at(6, 30)
    act(token, occ, :start)
    expect(json.dig(:data, :attendant_line)).to eq("Mdm Siti gets on at Point 1")
    travel_to at(6, 58)
    act(token, occ, :arrive, position: 0)
    id = SecureRandom.uuid
    act(token, occ, :leg_board, client_id: id, boarded: false)
    expect(json.dig(:data, :legs_after)).to eq([])
    act(token, occ, :leg_board, client_id: id, boarded: false) # offline retry: nothing new
    expect(json.dig(:meta, :replayed)).to be(true)

    items = bell
    expect(items.size).to eq(1)
    expect(items.first).to include(message: "Left without the bus attendant | Red Swastika AM 13", plate: "PD3318K", driver_name: "Kumar",
                                   attendant_name: "Mdm Siti", detail: "Kumar. PD3318K. Mdm Siti was not on the bus at 6:58\u00a0AM. Call the driver or the attendant")

    act(token, occ, :leg_board, boarded: true)
    expect(bell).to eq([])
  end

  it "ends the client's trip when the bus leaves the last point; the driver drops the attendant off, then completes" do
    occ = create_run
    token = driver_token("91234567")
    travel_to at(6, 0)
    act(token, occ, :start)
    act(token, occ, :leg_arrive, leg: "attendant_pickup")
    act(token, occ, :leg_board, boarded: true)
    act(token, occ, :leg_leave, leg: "attendant_pickup")
    travel_to at(7, 0)
    act(token, occ, :arrive, position: 0)
    act(token, occ, :leave, position: 0, force: true)
    travel_to at(7, 40)
    act(token, occ, :arrive, position: 1)
    act(token, occ, :leg_arrive, leg: "attendant_dropoff")
    expect([ error, json.dig(:error, :message) ]).to eq([ "leg_too_soon", "Leave the last point first" ])
    within_tenant(company) { expect(Portal::RunState.call(occ.reload)).to eq("started") }

    act(token, occ, :leave, position: 1, force: true)
    within_tenant(company) do
      occ.reload
      expect(occ.last_point_left_at).to eq(at(7, 40))
      expect(Portal::RunState.call(occ)).to eq("ended") # Q17: the client's trip is over
      expect(occ.ended_at).to be_nil # the driver's run is not
    end
    travel_to at(7, 50)
    act(token, occ, :leg_arrive, leg: "attendant_dropoff")
    act(token, occ, :complete)
    expect(json[:error]).to be_nil

    travel_to at(9, 0)
    OccurrenceCompleteJob.perform_now
    sign_in_as(admin)
    get api_v1_trip_history_run_path(occ.id)
    ba = json.dig(:data, :bus_attendant)
    expect(ba[:pickup]).to include(name: "Mdm Siti", at: "else", place: "Blk 139 Tampines St 11", planned_time: "06:20", boarded: true,
                                   arrived_at: be_present)
    expect(ba[:dropoff]).to include(place: "Bedok MRT Exit A", time_estimated: be_present, arrived_at: be_present, not_needed: false)
    expect(json.dig(:data, :log).pluck(:text)).to include("PD3318K arrived at the bus attendant's pick-up, Blk 139 Tampines St 11",
                                                          "Mdm Siti got on the bus", "PD3318K dropped off Mdm Siti at Bedok MRT Exit A")
  end

  it "lets the attendant get off at the last point after all (They Got Off Here)" do
    occ = create_run
    token = driver_token("91234567")
    travel_to at(6, 0)
    act(token, occ, :start)
    act(token, occ, :leg_skip, leg: "attendant_pickup")
    travel_to at(7, 0)
    act(token, occ, :arrive, position: 0)
    act(token, occ, :leave, position: 0, force: true)
    act(token, occ, :arrive, position: 1)
    act(token, occ, :leg_skip, leg: "attendant_dropoff")
    expect(json.dig(:data, :legs_after, 0, :event, :skipped_at)).to be_present
  end
end
