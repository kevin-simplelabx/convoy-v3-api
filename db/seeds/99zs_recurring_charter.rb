# V7-L1: a recurring weekday charter on Eric Pang's PD997M from a Monday at least 3 days ahead, so the Driver app shows one
# "New recurring trip" bell line, the Recurring label and `repeat`, without changing today's and tomorrow's samples.
# Safe to run twice (the trip keeps the day of the first seed).
with_company("SD") do
  unless Trip.kept.exists?(label: "seed-recurring-charter")
    Trips::Save.call(trip: Trip.new(label: "seed-recurring-charter"), user: User.find_by!(email: "ops@simpledrive.sg"), attributes: {
      kind: "ad_hoc", client_id: Client.kept.find_by!(name: "Google Asia Pacific").id, title: "Hotel Staff Transport",
      starts_on: (Date.current + 3).then { it.monday? ? it : it.next_occurring(:monday) }, days: [ 1, 2, 3, 4, 5 ], end_mode: "never",
      start_time: "06:15", end_time: "06:55", price: 90, pax: 8, trip_value: 1,
      stops_attributes: [
        { position: 0, name: "Marina Bay Sands, Staff Entrance", address: "10 Bayfront Avenue, Singapore 018956", lat: 1.2838, lng: 103.8591, use: "pu" },
        { position: 1, name: "HarbourFront MRT", address: "81 Telok Blangah Road, Singapore 098867", lat: 1.2653, lng: 103.8215, use: "do" }
      ],
      vehicle_requirements_attributes: [ { vehicle_type_id: VehicleType.find_by!(key: "van").id, count: 1 } ],
      vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: Vehicle.kept.find_by!(plate: "PD997M").id } ]
    })
  end
end
