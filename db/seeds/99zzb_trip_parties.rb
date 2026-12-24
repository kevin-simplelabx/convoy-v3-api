# V7-R1: trip parties. Every trip already gets its main party row (role client, billed) from the trip itself, and the
# sub-contracted samples with an End Customer get an end_customer row (not billed). This adds a one-off School Run we run
# for St. Stephen's School itself, so a `school` party row (billed) exists too. Safe to run twice (found by label).
with_company("SD") do
  next if Trip.kept.exists?(label: "seed-school-run-ours")

  admin = User.find_by!(email: "ops@simpledrive.sg")
  school = Client.kept.find_by!(name: "St. Stephen's School")
  Trips::Save.call(trip: Trip.new(label: "seed-school-run-ours"), user: admin, attributes: {
    kind: "school_run", direction: "home", client_id: school.id, title: "St. Stephen's Sports Day Return",
    starts_on: Date.current.next_occurring(:friday), start_time: "15:30", end_time: "16:15", price: 380,
    vehicle_requirements_attributes: [ { vehicle_type_id: VehicleType.find_by!(key: "van").id, count: 1 } ],
    stops_attributes: [
      { position: 0, name: "Bishan Stadium", use: "pu", scheduled_time: "15:30", lat: 1.3546, lng: 103.8508,
        address: "5 Bishan Street 14, Singapore 579783" },
      { position: 1, name: "St. Stephen's School", use: "do", scheduled_time: "16:15", lat: 1.3210, lng: 103.9220,
        address: "20 Siglap View, Singapore 455789" }
    ]
  })
end
