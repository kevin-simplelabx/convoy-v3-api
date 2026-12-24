require "rails_helper"

# V8-R1: standby and the bus attendant's pick-up / drop-off are trip legs. The Driver app gets them as legs_before /
# legs_after and records them with one set of actions (leg_arrive / leg_leave / leg_skip / leg_board), the standby_*
# actions being the same code. Standby itself is covered, unchanged, by standby_spec.rb.
RSpec.describe "Driver app trip legs" do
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
  let(:admin) { create(:user, :admin, company:) }

  before { travel_to Time.zone.local(2026, 11, 2, 6, 0) }

  def create_trip(standby: nil)
    sign_in_as(admin)
    post api_v1_trips_path, params: { trip: {
      kind: "ad_hoc", client_id: f[:client].id, starts_on: day.iso8601, start_time: "08:00", end_time: "09:00", price: 100, trip_value: 1, pax: 12,
      stops_attributes: [ { position: 0, name: "Jurong East MRT", use: "pu", lat: 1.3331, lng: 103.7422 },
                          { position: 1, name: "Mapletree Business City", use: "do", lat: 1.2747, lng: 103.7996 } ],
      vehicle_requirements_attributes: [ { vehicle_type_id: f[:type].id, count: 1 } ],
      vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: f[:bus].id } ], standby_attributes: standby
    }.compact }, as: :json
    expect(response).to have_http_status(:created), json.inspect
    within_tenant(company) { TripOccurrence.find_by!(trip_id: json.dig(:data, :id)) }
  end

  # The bus attendant's legs (the School Run form fills them, V8-D3; written directly here on an Ad Hoc trip).
  def attendant_legs(occ, pickup_at: "else", position: 0)
    within_tenant(company) do
      siti = Attendant.create!(name: "Mdm Siti", phone: "+6591112222")
      occ.trip.legs.create!(kind: "attendant_pickup", at: pickup_at, position:, attendant: siti,
                            name: pickup_at == "else" ? "Blk 139 Tampines St 11" : nil, lat: 1.3459, lng: 103.9441, time: "07:20",
                            notes_split: true, note: "Void deck", attendant_note: "Wait at the letterboxes")
      occ.trip.legs.create!(kind: "attendant_dropoff", at: "else", attendant: siti, name: "Bedok MRT", lat: 1.324, lng: 103.93,
                            time_estimated: "09:20")
    end
  end

  def act(token, occ, action, **params)
    post public_send(:"#{action}_api_v1_driver_app_run_path", occ.id), params: { client_id: SecureRandom.uuid, at: Time.current.iso8601, **params },
                                                                       headers: as(token), as: :json
    json
  end

  def error = json.dig(:error, :code)
  def at(h, m) = Time.zone.local(2026, 11, 3, h, m)

  it "keeps the standby as a leg (STI kind standby) with the same trip form fields" do
    occ = create_trip(standby: { location: "Jurong bus bay", lat: 1.334, lng: 103.742, minutes: 15 })
    within_tenant(company) do
      leg = occ.trip.reload.standby
      expect(leg).to be_a(TripStandby).and have_attributes(kind: "standby", at: "else", location: "Jurong bus bay", same: false, side: "before")
      expect(TripLeg.find(leg.id)).to be_a(TripStandby)
    end
    expect(json.dig(:data, :standby)).to include(location: "Jurong bus bay", same: false, minutes: 15)
  end

  it "walks the legs before Point 1 in the trip's order with the generic actions, then the drop-off after the last point" do
    occ = create_trip(standby: { location: "Jurong bus bay", lat: 1.334, lng: 103.742, minutes: 15 })
    attendant_legs(occ)
    token = driver_token("91234567")
    travel_to at(7, 0)
    act(token, occ, :start)

    before = json.dig(:data, :legs_before)
    expect(before.pluck(:kind)).to eq(%w[attendant_pickup standby])
    expect(before.first).to include(drive: true, time: "07:20", time_estimated: false, name: "Blk 139 Tampines St 11", note: "Void deck",
                                    attendant: { name: "Mdm Siti", phone: "+65 9111 2222" }, photos: [])
    expect(before.first).not_to have_key(:attendant_note)
    expect(before.last).to include(kind: "standby", drive: true, time: "07:45", minutes: 15)
    expect(json.dig(:data, :legs_after).first).to include(kind: "attendant_dropoff", time: "09:20", time_estimated: true)

    act(token, occ, :standby_arrive)
    expect([ error, json.dig(:error, :message) ]).to eq([ "leg_order", "Finish the bus attendant's pick-up first, or skip it" ])
    act(token, occ, :arrive, position: 0)
    expect([ error, json.dig(:error, :message) ]).to eq([ "leg_open", "Finish the bus attendant's pick-up first, or skip it" ])
    act(token, occ, :leg_arrive, leg: "lunch")
    expect(json).to have_error_field("leg", code: "not_in_list")

    act(token, occ, :leg_arrive, leg: "attendant_pickup")
    act(token, occ, :leg_board, boarded: false)
    expect(json.dig(:data, :legs_after)).to eq([]) # not on board: no drop-off
    act(token, occ, :leg_board, boarded: true)
    act(token, occ, :leg_leave, leg: "attendant_pickup")
    expect(json.dig(:data, :legs_before, 0, :event)).to include(boarded: true, arrived_at: be_present, left_at: be_present)

    act(token, occ, :leg_skip, leg: "standby")
    expect(json.dig(:data, :standby, :times, :skipped_at)).to be_present
    act(token, occ, :leg_arrive, leg: "attendant_dropoff")
    expect(error).to eq("leg_too_soon")

    act(token, occ, :arrive, position: 0)
    expect(response).to have_http_status(:ok), json.inspect
    act(token, occ, :leave, position: 0)
    act(token, occ, :leg_board, boarded: false)
    expect(error).to eq("board_closed")
    act(token, occ, :arrive, position: 1)
    act(token, occ, :leave, position: 1, force: true) # V8-D4: the drop-off once the bus left the last point
    act(token, occ, :leg_arrive, leg: "attendant_dropoff")
    act(token, occ, :leg_leave, leg: "attendant_dropoff")
    expect(json.dig(:data, :legs_after, 0, :event)).to include(arrived_at: be_present, left_at: be_present)
    within_tenant(company) do
      expect(OccurrenceLegEvent.where(occurrence_id: occ.id).order(:kind).pluck(:kind)).to eq(%w[attendant_dropoff attendant_pickup standby])
    end
  end

  it "puts standby first when the trip says so, and has no drive for an attendant at the first stop" do
    occ = create_trip(standby: { location: "Jurong bus bay", lat: 1.334, lng: 103.742, minutes: 15 })
    attendant_legs(occ, pickup_at: "stop", position: 1)
    token = driver_token("91234567")
    travel_to at(7, 0)
    act(token, occ, :start)
    expect(json.dig(:data, :legs_before).map { it.values_at(:kind, :drive, :name) }).to eq([ [ "standby", true, "Jurong bus bay" ], [ "attendant_pickup", false, nil ] ])
    act(token, occ, :leg_arrive, leg: "attendant_pickup")
    expect(error).to eq("no_leg")
    act(token, occ, :leg_arrive, leg: "standby")
    act(token, occ, :leg_leave, leg: "standby")
    act(token, occ, :arrive, position: 0)
    act(token, occ, :leg_board, boarded: true) # at Point 1, before the bus leaves it
    expect(json.dig(:data, :legs_before, 1, :event, :boarded)).to be(true)
  end

  it "gives a dry run no attendant legs" do
    occ = create_trip
    attendant_legs(occ)
    within_tenant(company) do
      occ.trip.update_columns(kind: "dry_run") # rubocop:disable Rails/SkipsModelValidations
      expect(Occurrences::Legs.for(occ.reload)).to eq(before: [], after: [])
    end
  end
end
