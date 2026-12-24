# V7-A1: a Missed run on SimpleDrive (prototype "Client Visit (Sample)"): yesterday 09:00 on Eric Pang's PD997M, never started in the
# Driver app, so Occurrences::Complete marks it Missed (red on the Scheduler, Trips > Missed, "missed" in Earnings, still billed).
# Runs last: every other past sample run counts as driven first. Safe to run twice (the trip keeps the day of the first seed).
with_company("SD") do
  unless Trip.kept.exists?(label: MISSED_SAMPLE)
    Trips::Save.call(trip: Trip.new(label: MISSED_SAMPLE), user: User.find_by!(email: "ops@simpledrive.sg"), attributes: {
      kind: "ad_hoc", client_id: Client.kept.find_by!(name: "Google Asia Pacific").id, title: "Client Visit (Sample)",
      starts_on: Date.yesterday, start_time: "09:00", end_time: "09:45", price: 90, pax: 6, trip_value: 1,
      stops_attributes: [
        { position: 0, name: "Harbourfront Centre", address: "1 Maritime Square, Singapore 099253", lat: 1.2644, lng: 103.8203, use: "pu" },
        { position: 1, name: "Mapletree Business City", address: "70 Pasir Panjang Road, Singapore 117371", lat: 1.2747, lng: 103.7993, use: "do" }
      ],
      vehicle_requirements_attributes: [ { vehicle_type_id: VehicleType.find_by!(key: "van").id, count: 1 } ],
      vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: Vehicle.kept.find_by!(plate: "PD997M").id } ]
    })
  end
  complete_past_runs
end
