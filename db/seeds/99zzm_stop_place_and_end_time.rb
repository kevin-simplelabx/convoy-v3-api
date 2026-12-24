# V8-R3 / C1 / C2: one SimpleDrive Ad Hoc trip tomorrow (Unassigned) showing the stop place fields and the end time:
# - stop 1 renamed "Google Tower 3 Taxi Stand" after picking Mapletree Business City, its pin moved to the taxi stand
#   (Reset Pin goes back to the place picked); one note for the driver and riders;
# - stop 2 with no time (middle stops may have none), an address typed by hand and different notes (gate code for the
#   driver only);
# - the drop-off time set (08:49): the end time is that time (`end_source: set`), not a worked-out one;
# - a standby area whose pin was moved from the place picked.
# Safe to run twice.
STOP_PLACE_SAMPLE = "seed-stop-place-end-time".freeze

with_company("SD") do
  next if Trip.kept.exists?(label: STOP_PLACE_SAMPLE)

  mbc = { name: "Mapletree Business City", lat: 1.2747, lng: 103.7993, address: "70 Pasir Panjang Road, Singapore 117371" }
  Trips::Save.call(trip: Trip.new(label: STOP_PLACE_SAMPLE), user: User.find_by!(email: "ops@simpledrive.sg"), attributes: {
    kind: "ad_hoc", client_id: Client.kept.find_by!(name: "Google Asia Pacific").id, title: "Google Offsite (Stop Times Set)",
    starts_on: Date.current + 1, start_time: "08:00", end_time: "09:30", end_source: "road", stop_times_set: true,
    price: 120, pax: 12, trip_value: 1,
    vehicle_requirements_attributes: [ { vehicle_type_id: VehicleType.find_by!(key: "van").id, count: 1 } ],
    standby_attributes: { location: "Pasir Panjang Road Bus Bay", minutes: 10, lat: 1.2752, lng: 103.7987, place: mbc,
                          note: "Wait in the bus bay, not on the road" },
    stops_attributes: [
      { position: 0, name: "Google Tower 3 Taxi Stand", use: "pu", scheduled_time: "08:00", lat: 1.2749, lng: 103.7989,
        address: mbc[:address], place: mbc, notes_split: false, driver_note: "Wait at the taxi stand by Tower 3" },
      { position: 1, name: "Alexandra Retail Centre", use: "both", lat: 1.2741, lng: 103.8015,
        address: "460 Alexandra Road (side gate), Singapore 119963", address_by_hand: true,
        place: { name: "Alexandra Retail Centre", lat: 1.2741, lng: 103.8015, address: "460 Alexandra Road, Singapore 119963" },
        notes_split: true, driver_note: "Gate code 4512", rider_note: "Meet at the lobby" },
      { position: 2, name: "Gardens by the Bay", use: "do", scheduled_time: "08:49", lat: 1.2816, lng: 103.8636,
        address: "18 Marina Gardens Drive, Singapore 018953",
        place: { name: "Gardens by the Bay", lat: 1.2816, lng: 103.8636, address: "18 Marina Gardens Drive, Singapore 018953" } }
    ]
  })
end
