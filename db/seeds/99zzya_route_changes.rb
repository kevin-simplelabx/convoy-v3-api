# V9-R3 / C2: trips just changed in Edit Trip, for the Changes box of the drawer (who has been told, Tell Now, Change Time).
# - DBS Evening Run (repeats): 10 minutes earlier and one more stop from the Monday after next; the driver waits until the last
#   working day before at 9:00 AM.
# - Greenridge School Run: a new student and a moved stop from the same Monday; the driver was told at once, parents are counted.
# Made once; safe to run twice.
with_company("SD") do
  admin = User.find_by!(email: "ops@simpledrive.sg")
  bus = Vehicle.kept.find_by!(plate: "PD2030P")
  start = Date.current.next_occurring(:monday)
  base = { client_id: Client.kept.find_by!(name: "DBS Bank").id, days: [ 1, 2, 3, 4, 5 ], end_mode: "never", starts_on: start,
           vehicle_requirements_attributes: [ { vehicle_type_id: VehicleType.find_by!(key: "van").id, count: 1 } ], vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: bus.id } ] }

  make = lambda do |label, attributes|
    Trip.kept.find_by(label:) || Trips::Save.call(trip: Trip.new(label:), user: admin, attributes: base.merge(attributes)).trip
  end
  change = lambda do |trip, tell, attributes|
    next if RouteChange.exists?(trip_id: trip.id) || trip.trip_revisions.reload.many?

    Trips::SaveFrom.call(trip:, user: admin, from: trip.starts_on + 7, tell:, attributes:)
  end

  evening = make.call("seed-route-change-evening", {
    kind: "ad_hoc", title: "DBS Evening Run", start_time: "19:30", end_time: "20:10", pax: 12, price: 90,
    stops_attributes: [ { position: 0, name: "DBS Asia Central", address: "12 Marina Boulevard, Singapore 018982", lat: 1.2795, lng: 103.8540, use: "pu" },
                        { position: 1, name: "Tampines MRT", address: "20 Tampines Central 1, Singapore 529538", lat: 1.3534, lng: 103.9452, use: "do" } ]
  })
  tampines = evening.stops.find { it.name == "Tampines MRT" }
  change.call(evening, {}, { start_time: "19:20", stops_attributes: [
    { id: tampines.line_id, position: 2 }, { position: 1, name: "Bedok MRT", address: "315 New Upper Changi Road, Singapore 467347", lat: 1.3240, lng: 103.9300, use: "do" }
  ] })

  school = make.call("seed-route-change-school", {
    kind: "school_run", direction: "to_school", title: "Greenridge School Run", price: 110,
    stops_attributes: [
      { position: 0, name: "Blk 412 Bukit Panjang", scheduled_time: "06:20", students_attributes: [ { position: 0, name: "Aiden Koh", class_name: "P3", parent_name: "Mrs Koh", phone: "+6591550101" } ] },
      { position: 1, name: "Blk 230 Petir Rd", scheduled_time: "06:32", students_attributes: [ { position: 0, name: "Farah Aziz", class_name: "P5", parent_name: "Mdm Aziz", phone: "+6591550102" } ] },
      { position: 2, name: "Greenridge School", scheduled_time: "06:55" }
    ]
  })
  first, second = school.stops.to_a
  change.call(school, { driver_mode: "now" }, { stops_attributes: [
    { id: first.line_id, name: "Blk 415 Bukit Panjang" },
    { id: second.line_id, students_attributes: [ { position: 1, name: "Ryan Lee", class_name: "P1", parent_name: "Mr Lee", phone: "+6591550103" } ] }
  ] })
end
