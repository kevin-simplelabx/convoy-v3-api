# V9-R2: a repeating trip with versions (Scheduler, trip form `version`, Driver app). DBS Campus Run, Mon to Fri 10:30 from next Monday:
# - from the Monday after: 10 minutes earlier, with one more stop (Trips::SaveFrom, From Date);
# - on that Wednesday only: another drop-off gate and a note (One Day); Thursday is as Tuesday again.
# Made once; safe to run twice.
with_company("SD") do
  admin = User.find_by!(email: "ops@simpledrive.sg")
  label = "seed-trip-revisions"
  trip = Trip.kept.find_by(label:)
  trip ||= Trips::Save.call(trip: Trip.new(label:), user: admin, attributes: {
    kind: "ad_hoc", client_id: Client.kept.find_by!(name: "DBS Bank").id, title: "DBS Campus Run", starts_on: Date.current.next_occurring(:monday),
    days: [ 1, 2, 3, 4, 5 ], end_mode: "never", start_time: "10:30", end_time: "11:10", pax: 18, price: 90, notes: "Wait at Tower 3 lobby",
    stops_attributes: [
      { position: 0, name: "DBS Asia Central", address: "12 Marina Boulevard, Singapore 018982", lat: 1.2795, lng: 103.8540, use: "pu" },
      { position: 1, name: "Nanyang Polytechnic", address: "180 Ang Mo Kio Avenue 8, Singapore 569830", lat: 1.3801, lng: 103.8490, use: "do" }
    ],
    vehicle_requirements_attributes: [ { vehicle_type_id: VehicleType.find_by!(key: "van").id, count: 1 } ],
    vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: Vehicle.kept.find_by!(plate: "PD2030P").id } ]
  }).trip

  if trip.trip_revisions.reload.one?
    monday = trip.starts_on + 7
    campus = trip.stops.find { it.name == "Nanyang Polytechnic" }.line_id
    Trips::SaveFrom.call(trip:, user: admin, from: monday, attributes: {
      start_time: "10:20", stops_attributes: [
        { id: campus, position: 2 },
        { position: 1, name: "Bishan MRT", address: "200 Bishan Road, Singapore 579827", lat: 1.3510, lng: 103.8484, use: "both" }
      ]
    })
    Trips::SaveFrom.call(trip:, user: admin, from: monday + 2, one_day: true, attributes: {
      notes: "Exam day: use the Block A gate", stops_attributes: [ { id: campus, name: "Nanyang Polytechnic (Block A Gate)", lat: 1.3789, lng: 103.8499 } ]
    })
  end
end
