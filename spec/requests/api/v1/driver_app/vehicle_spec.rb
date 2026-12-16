require "rails_helper"

# Convoy Driver app › Switch Vehicle: the office moves the driver to another bus from 06:30 (Edit Vehicle, default
# driver from a time); Drive shows the switch card; the handover takes all six photos (one marked up) and the
# declaration, once per client_id; My Vehicle Today follows the time; Vehicle History lists the buses driven.
RSpec.describe "Driver app vehicle switch" do
  include ActionDispatch::TestProcess::FixtureFile

  let(:company) { create(:company, name: "SimpleDrive") }
  let(:day) { Date.new(2026, 11, 3) }
  let!(:f) do
    within_tenant(company) do
      ahmad = create(:driver, name: "Ahmad", phone: "+6591234567")
      old_bus = create(:vehicle, plate: "PC8812K", fuel_type: "diesel")
      new_bus = create(:vehicle, plate: "PC1234X", fuel_type: "hybrid")
      other = create(:vehicle, plate: "PD9999Z")
      old_bus.driver_schedules.create!(driver: ahmad, starts_on: Date.new(2026, 10, 1))
      new_bus.driver_schedules.create!(driver: ahmad, starts_on: day, start_time: "06:30")
      old_bus.driver_schedules.create!(driver: nil, starts_on: day, start_time: "06:30")
      [ [ old_bus, 360 ], [ new_bus, 480 ] ].each_with_index do |(bus, start), i|
        trip = create(:trip, start_time: Clock.hm(start), end_time: Clock.hm(start + 40), starts_on: day)
        trip.vehicle_slots.create!(slot_no: 1, vehicle: bus)
        Occurrences::Sync.call(trips: [ trip ])
        # The 06:00 run was driven in the app; the 08:00 one is still to come (not in Vehicle History).
        TripOccurrence.find_by!(trip:).update_columns(status: "completed", started_at: day.in_time_zone.change(hour: 6), ended_at: day.in_time_zone.change(hour: 6, min: 40)) if i.zero?
      end
      { ahmad:, old_bus:, new_bus:, other: }
    end
  end

  def photos(skip: nil)
    VehicleHandover::SIDES.reject { it == skip }.index_with { fixture_file_upload("photo.png", "image/png") }
  end

  it "shows the switch, takes the handover once, and follows the time for the bus today" do
    travel_to Time.zone.local(2026, 11, 3, 6, 0)
    token = driver_token("91234567")

    get api_v1_driver_app_vehicle_path, headers: as(token)
    expect(json.dig(:data, :current)).to include(plate: "PC8812K", fuel: "diesel")
    expect(json.dig(:data, :switches, 0, :vehicle)).to include(plate: "PC1234X", fuel: "hybrid")
    expect(json.dig(:data, :switches).map { [ it.dig(:vehicle, :plate), Time.zone.parse(it[:starts_at]), it[:handover_done] ] })
      .to eq([ [ "PC1234X", Time.zone.local(2026, 11, 3, 6, 30), false ] ])
    get api_v1_driver_app_runs_path, headers: as(token)
    expect(json[:data].map { it.dig(:vehicle, :plate) }).to eq(%w[PC8812K PC1234X])
    expect(json.dig(:meta, :vehicle_switches, 0)).to include(vehicle: { id: f[:new_bus].id, plate: "PC1234X" }, handover_done: false)

    id = SecureRandom.uuid
    post api_v1_driver_app_vehicle_handovers_path, params: { client_id: id, vehicle_id: f[:new_bus].id, photos: photos(skip: "inside"), declaration: true }, headers: as(token)
    expect(json[:error]).to include(code: "photos_needed", details: { missing: [ "inside" ] })
    post api_v1_driver_app_vehicle_handovers_path, params: { client_id: id, vehicle_id: f[:new_bus].id, photos: photos }, headers: as(token)
    expect(json.dig(:error, :code)).to eq("declaration_needed")
    post api_v1_driver_app_vehicle_handovers_path, params: { client_id: id, vehicle_id: f[:other].id, photos:, declaration: true }, headers: as(token)
    expect(json.dig(:error, :code)).to eq("not_your_bus")

    post api_v1_driver_app_vehicle_handovers_path, params: { client_id: id, vehicle_id: f[:new_bus].id, photos:, declaration: true,
                                                             highlights: { "0" => { marks: "[]" } } }, headers: as(token)
    expect(json.dig(:error, :details)).to eq(highlights: [ "photo is missing" ])
    eleven = 11.times.to_h { [ it.to_s, { photo: fixture_file_upload("photo.png", "image/png") } ] }
    post api_v1_driver_app_vehicle_handovers_path, params: { client_id: id, vehicle_id: f[:new_bus].id, photos:, declaration: true, highlights: eleven },
                                                   headers: as(token)
    expect(json.dig(:error, :message)).to eq("Add 10 highlight photos at most")

    params = { client_id: id, vehicle_id: f[:new_bus].id, photos:, declaration: true, note: "Scratch on the rear bumper",
               marked: { back: fixture_file_upload("photo.png", "image/png") }, marks: { back: [ { kind: "circle", x: 120, y: 200, r: 30 } ].to_json },
               highlights: { "0" => { photo: fixture_file_upload("photo.png", "image/png"), marked: fixture_file_upload("photo.png", "image/png"),
                                      marks: [ { kind: "path", d: "M10 10 L50 50", color: "#E53935" } ].to_json },
                             "1" => { photo: fixture_file_upload("photo.png", "image/png") } } }
    post api_v1_driver_app_vehicle_handovers_path, params:, headers: as(token)
    expect(response).to have_http_status(:created), json.inspect
    expect(json[:data]).to include(vehicle: { id: f[:new_bus].id, plate: "PC1234X" }, note: "Scratch on the rear bumper")
    expect(json.dig(:data, :photos).pluck(:side, :label)).to eq(VehicleHandover::SIDES.zip(VehicleHandover::SIDE_LABELS.values))
    back = json.dig(:data, :photos).find { it[:side] == "back" }
    expect(back).to include(marked_photo: hash_including(:url), marks: [ { kind: "circle", x: 120, y: 200, r: 30 } ])
    expect(json.dig(:data, :highlights).map { [ it[:photo].present?, it[:marked_photo].present?, it[:marks] ] })
      .to eq([ [ true, true, [ { kind: "path", d: "M10 10 L50 50", color: "#E53935" } ] ], [ true, false, [] ] ])
    post api_v1_driver_app_vehicle_handovers_path, params:, headers: as(token)
    expect(json[:meta]).to eq(replayed: true)
    expect(within_tenant(company) { VehicleHandover.count }).to eq(1)

    get api_v1_driver_app_runs_path, headers: as(token)
    expect(json.dig(:meta, :vehicle_switches, 0, :handover_done)).to be(true)

    travel_to Time.zone.local(2026, 11, 3, 7, 0)
    get api_v1_driver_app_vehicle_path, headers: as(token)
    expect(json[:data]).to include(switches: [], handovers: [ hash_including(vehicle: { id: f[:new_bus].id, plate: "PC1234X" }) ])
    expect(json.dig(:data, :current)).to include(plate: "PC1234X", since: "2026-11-03", since_time: "06:30")

    get history_api_v1_driver_app_vehicle_path, params: { month: "2026-11" }, headers: as(token)
    expect(json.dig(:data, :days)).to eq([ { date: "2026-11-03", vehicles: [ { id: f[:old_bus].id, plate: "PC8812K", runs: 1 } ] } ])
    expect(json.dig(:data, :handovers).size).to eq(1)
  end

  # V4-A3: a bus given to the driver from today shows Take Over (switches) until the handover is done, even once it has started.
  it "keeps a bus that started today in switches until its handover is done" do
    travel_to Time.zone.local(2026, 11, 3, 9, 0)
    token = driver_token("91234567")
    get api_v1_driver_app_vehicle_path, headers: as(token)
    expect(json.dig(:data, :current, :plate)).to eq("PC1234X")
    expect(json.dig(:data, :switches).map { [ it.dig(:vehicle, :plate), it[:handover_done] ] }).to eq([ [ "PC1234X", false ] ])
    get api_v1_driver_app_runs_path, headers: as(token)
    expect(json.dig(:meta, :vehicle_switches).map { it[:handover_done] }).to eq([ false ])

    post api_v1_driver_app_vehicle_handovers_path, params: { client_id: SecureRandom.uuid, vehicle_id: f[:new_bus].id, photos: photos, declaration: true }, headers: as(token)
    expect(response).to have_http_status(:created), json.inspect
    get api_v1_driver_app_vehicle_path, headers: as(token)
    expect(json.dig(:data, :switches)).to eq([])
  end

  it "marks a handover photo up again with the pencil (by side or id, own handovers only, [] clears it) and ignores junk shapes" do
    travel_to Time.zone.local(2026, 11, 3, 6, 0)
    token = driver_token("91234567")
    post api_v1_driver_app_vehicle_handovers_path, params: { client_id: SecureRandom.uuid, vehicle_id: f[:new_bus].id, photos:, declaration: true }, headers: as(token)
    handover = json[:data]
    front = handover[:photos].find { it[:side] == "front" }
    expect(front[:marks]).to eq([])

    shapes = [ { kind: "circle", x: 100, y: 80, r: 24, color: "#E53935" }, { kind: "path", d: "M10 10 L50 50", color: "#1E88E5" }, "junk" ]
    patch api_v1_driver_app_vehicle_handover_photo_path(handover[:id], front[:id]), params: { marks: shapes.to_json,
                                                                                               marked: fixture_file_upload("photo.png", "image/png") }, headers: as(token)
    expect(response).to have_http_status(:ok), json.inspect
    expect(json.dig(:data, :photos).find { it[:side] == "front" }).to include(marked_photo: hash_including(:url), marks: [
      { kind: "circle", x: 100, y: 80, r: 24, color: "#E53935" }, { kind: "path", d: "M10 10 L50 50", color: "#1E88E5" } ])

    patch api_v1_driver_app_vehicle_handover_photo_path(handover[:id], "left"), params: { marks: [ { kind: "circle", x: 1, y: 2, r: 3 } ] }, headers: as(token), as: :json
    expect(json.dig(:data, :photos).find { it[:side] == "left" }[:marks]).to eq([ { kind: "circle", x: 1, y: 2, r: 3 } ])
    patch api_v1_driver_app_vehicle_handover_photo_path(handover[:id], "front"), params: { marks: [] }, headers: as(token), as: :json
    expect(json.dig(:data, :photos).find { it[:side] == "front" }[:marks]).to eq([])

    other = within_tenant(company) { create(:driver, name: "Other", phone: "+6598765432") }
    patch api_v1_driver_app_vehicle_handover_photo_path(handover[:id], "front"), params: { marks: [] }, headers: as(driver_token("98765432")), as: :json
    expect(response).to have_http_status(:not_found)
    expect(other).to be_present
  end
end
