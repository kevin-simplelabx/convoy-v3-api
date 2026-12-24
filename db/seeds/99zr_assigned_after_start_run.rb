# V7-A2: an Assigned After Start run on SimpleDrive: a trip for yesterday 14:00 on Eric Pang's PD997M entered today (by the
# first seed), so it shows grey-striped on the Scheduler, under Trips > Assigned After Start and "assigned_after_start" in the
# Driver app. Safe to run twice (the trip keeps the day of the first seed).
with_company("SD") do
  unless Trip.kept.exists?(label: AFTER_SAMPLE)
    Trips::Save.call(trip: Trip.new(label: AFTER_SAMPLE), user: User.find_by!(email: "ops@simpledrive.sg"), attributes: {
      kind: "ad_hoc", client_id: Client.kept.find_by!(name: "Google Asia Pacific").id, title: "Airport Pick-up (Entered Late)",
      starts_on: Date.yesterday, start_time: "14:00", end_time: "14:45", price: 90, pax: 4, trip_value: 1,
      stops_attributes: [
        { position: 0, name: "Changi Airport Terminal 3", address: "65 Airport Boulevard, Singapore 819663", lat: 1.3554, lng: 103.9864, use: "pu" },
        { position: 1, name: "Mapletree Business City", address: "70 Pasir Panjang Road, Singapore 117371", lat: 1.2747, lng: 103.7993, use: "do" }
      ],
      vehicle_requirements_attributes: [ { vehicle_type_id: VehicleType.find_by!(key: "van").id, count: 1 } ],
      vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: Vehicle.kept.find_by!(plate: "PD997M").id } ]
    })
  end
end

# V7-A3: the same, for yesterday 17:00, already marked Completed by the office (drawer switch on).
with_company("SD") do
  unless Trip.kept.exists?(label: OFFICE_DONE_SAMPLE)
    Trips::Save.call(trip: Trip.new(label: OFFICE_DONE_SAMPLE), user: User.find_by!(email: "ops@simpledrive.sg"), attributes: {
      kind: "ad_hoc", client_id: Client.kept.find_by!(name: "Google Asia Pacific").id, title: "Airport Drop-off (Marked Completed)",
      starts_on: Date.yesterday, start_time: "17:00", end_time: "17:45", price: 90, pax: 4, trip_value: 1,
      stops_attributes: [
        { position: 0, name: "Changi Airport Terminal 3", address: "65 Airport Boulevard, Singapore 819663", lat: 1.3554, lng: 103.9864, use: "pu" },
        { position: 1, name: "Mapletree Business City", address: "70 Pasir Panjang Road, Singapore 117371", lat: 1.2747, lng: 103.7993, use: "do" }
      ],
      vehicle_requirements_attributes: [ { vehicle_type_id: VehicleType.find_by!(key: "van").id, count: 1 } ],
      vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: Vehicle.kept.find_by!(plate: "PD997M").id } ]
    })
  end

  trip = Trip.kept.find_by!(label: OFFICE_DONE_SAMPLE)
  run = TripOccurrence.find_by!(trip_id: trip.id)
  Occurrences::Edit.new(run, User.find_by!(email: "ops@simpledrive.sg")).office_done!(true) if run.after_start?
end

# The last word on sample history, in every company: also those no earlier file completed.
Company.pluck(:code).each { |code| with_company(code) { complete_past_runs } }
