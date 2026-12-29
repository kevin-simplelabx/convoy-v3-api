# V9-D1 / D2: a route change of Eric Pang's (Driver app sample +65 9210 4100, bus PD997M) that starts on the next school day and he has not seen.
# "St. Stephen's Van AM" (School Run, 7:05): five minutes earlier, the second stop moves across the road, one student joins. Sent at once.
# - Driver app: the card on Drive, CHANGED on that day in Plan, What Changed, Got It.
# - Convoy OS (ops@simpledrive.sg made it): from 5 PM the day before, bell › Trips, Live Ops of the client, St. Stephen's School Live Ops, Route Changes, Mark as Told.
# Safe to run twice; run again after its first day, it changes the route back (or over again) from the next school day.
with_company("SD") do
  ops = User.find_by!(email: "ops@simpledrive.sg")
  bus = Vehicle.kept.find_by!(plate: "PD997M")
  client = Client.kept.find_by!(name: "St. Stephen's School")
  label = "seed-route-change-eric"
  from = (1..3).map { Date.current + it }.find(&:on_weekday?)

  trip = Trip.kept.find_by(label:) || Trips::Save.call(trip: Trip.new(label:), user: ops, attributes: {
    kind: "school_run", direction: "to_school", client_id: client.id, title: "St. Stephen's Van AM", starts_on: Date.current, days: [ 1, 2, 3, 4, 5 ], end_mode: "never", price: 120, trip_value: 1,
    vehicle_requirements_attributes: [ { vehicle_type_id: VehicleType.find_by!(key: "van").id, count: 1 } ], vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: bus.id } ],
    stops_attributes: [
      { position: 0, name: "Blk 20 Chai Chee Rd", scheduled_time: "07:05", lat: 1.3262, lng: 103.9226,
        students_attributes: [ { position: 0, name: "Chloe Ng", class_name: "P4", parent_name: "Mrs Ng", phone: "+6591550201" } ] },
      { position: 1, name: "Blk 55 Chai Chee Dr", scheduled_time: "07:15", lat: 1.3257, lng: 103.9243,
        students_attributes: [ { position: 0, name: "Lucas Teo", class_name: "P2", parent_name: "Mr Teo", phone: "+6591550202" } ] },
      { position: 2, name: "St. Stephen's School", scheduled_time: "07:35", lat: 1.3138, lng: 103.9283 }
    ]
  }).trip

  unless RouteChange.exists?(trip_id: trip.id, from_on: Date.tomorrow..)
    standing = Trip.find(trip.id).on(from)
    first, second = standing.stops.to_a
    zara = second.students.find { it.name == "Zara Rahman" }
    Trips::SaveFrom.call(trip: Trip.find(trip.id), user: ops, from:, tell: { driver_mode: "now" }, attributes: { stops_attributes: [
      { id: first.line_id, scheduled_time: first.scheduled_time == 420 ? "07:05" : "07:00" },
      { id: second.line_id, name: zara ? "Blk 55 Chai Chee Dr" : "Blk 61 Chai Chee Rd", lat: zara ? 1.3257 : 1.3275, lng: zara ? 103.9243 : 103.9242,
        students_attributes: [ zara ? { id: zara.id, _destroy: true } : { position: 1, name: "Zara Rahman", class_name: "P1", parent_name: "Mr Rahman", phone: "+6591550203", note: "Comes with her helper" } ] }
    ] })
  end
end
