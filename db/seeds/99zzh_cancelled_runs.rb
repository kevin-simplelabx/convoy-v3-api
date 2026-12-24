# V8-A3: cancelled runs. Two SimpleDrive one-off trips the evening after tomorrow on Eric Pang's van PD997M (Driver app
# sample +65 9210 4100), both cancelled by ops@simpledrive.sg:
# - "Client Dinner Transfer (Back On)", 21:00: cancelled, then restored. Eric's bell has Trip cancelled + Trip back on
#   (trip.cancelled / trip.restored) and the card shows back { at, by }.
# - "Late Shift Pick-up (Cancelled, Moved)", 22:00: cancelled, then re-timed to 22:30 and moved to PD1125G while
#   cancelled: it stays cancelled there and nobody else is told (Eric only has its Trip cancelled line). Restore it in
#   the Scheduler drawer to bring it back on PD1125G at 22:30.
# Not tomorrow: Eric and Frankie Ho swap buses from 12:00 tomorrow (seed 95), so Frankie would drive them.
# Safe to run twice (the trips keep the day of the first seed).

with_company("SD") do
  ops = User.find_by!(email: "ops@simpledrive.sg")
  client_id = Client.kept.find_by!(name: "Google Asia Pacific").id
  van = VehicleType.find_by!(key: "van").id
  eric_van = Vehicle.kept.find_by!(plate: "PD997M")
  stops = [
    { position: 0, name: "Mapletree Business City", address: "70 Pasir Panjang Road, Singapore 117371", lat: 1.2747, lng: 103.7993, use: "pu" },
    { position: 1, name: "Marina Bay Sands", address: "10 Bayfront Avenue, Singapore 018956", lat: 1.2834, lng: 103.8607, use: "do" }
  ]
  make = lambda do |label, title, start|
    next if Trip.kept.exists?(label:)

    trip = Trips::Save.call(trip: Trip.new(label:), user: ops, attributes: {
      kind: "ad_hoc", client_id:, title:, starts_on: Date.current + 2, start_time: start, end_time: Clock.hm(Clock.minutes(start) + 40),
      price: 80, pax: 4, trip_value: 1, stops_attributes: stops,
      vehicle_requirements_attributes: [ { vehicle_type_id: van, count: 1 } ], vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: eric_van.id } ]
    }).trip
    TripOccurrence.find_by!(trip_id: trip.id)
  end

  if (run = make.("seed-cancelled-back-on", "Client Dinner Transfer (Back On)", "21:00"))
    Occurrences::Edit.new(run, ops).cancel!
    Occurrences::Edit.new(run.reload, ops).restore!
  end

  if (run = make.("seed-cancelled-moved", "Late Shift Pick-up (Cancelled, Moved)", "22:00"))
    Occurrences::Edit.new(run, ops).cancel!
    Occurrences::Edit.new(run.reload, ops).shift_today!("22:30")
    Occurrences::Move.call(occurrence: run.reload, vehicle: Vehicle.kept.find_by!(plate: "PD1125G"), scope: "one", user: ops)
  end
end
