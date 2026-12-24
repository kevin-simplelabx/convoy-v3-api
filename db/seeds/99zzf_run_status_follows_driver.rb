# V8-A2: the status follows the driver, not the clock. Two SimpleDrive samples (complete_past_runs leaves both alone):
# - Not Started: today, due 20 minutes before the first seed, on PD6604E (no driver of its own, so no sample Driver app
#   account sees it), never started (orange on the Scheduler, Trips > Not Started, Live Ops Needs Attention "Not started");
#   it turns Missed 2 hours after its start. Seeding again within those 2 hours undoes the Live Map sample's start.
# - No Vehicle: yesterday 11:00 with no bus; it stays unassigned (not completed by the clock): Trip History "Not Run".
# Safe to run twice (the trips keep the day of the first seed).
with_company("SD") do
  ops = User.find_by!(email: "ops@simpledrive.sg")
  client_id = Client.kept.find_by!(name: "Google Asia Pacific").id
  stops = [
    { position: 0, name: "Changi Airport Terminal 1", address: "80 Airport Boulevard, Singapore 819642", lat: 1.3612, lng: 103.9894, use: "pu" },
    { position: 1, name: "Mapletree Business City", address: "70 Pasir Panjang Road, Singapore 117371", lat: 1.2747, lng: 103.7993, use: "do" }
  ]
  van = VehicleType.find_by!(key: "van").id

  unless Trip.kept.exists?(label: NOT_STARTED_SAMPLE)
    now = Time.current
    start = (((now.hour * 60) + now.min - 20) / 5 * 5).clamp(0, 23 * 60)
    Trips::Save.call(trip: Trip.new(label: NOT_STARTED_SAMPLE), user: ops, attributes: {
      kind: "ad_hoc", client_id:, title: "Airport Pick-up (Not Started)", starts_on: now.to_date,
      start_time: Clock.hm(start), end_time: Clock.hm(start + 45), price: 90, pax: 3, trip_value: 1, stops_attributes: stops,
      vehicle_requirements_attributes: [ { vehicle_type_id: van, count: 1 } ],
      vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: Vehicle.kept.find_by!(plate: "PD6604E").id } ]
    })
    # Entered before its start, as a real trip would be (not Assigned After Start).
    TripOccurrence.where(trip_id: Trip.kept.find_by!(label: NOT_STARTED_SAMPLE).id)
                  .update_all("vehicle_assigned_at = starts_at - interval '1 day', " \
                              "driver_assigned_at = CASE WHEN driver_assigned_at IS NOT NULL THEN starts_at - interval '1 day' END") # rubocop:disable Rails/SkipsModelValidations
  end

  # The Live Map sample (98_live_map, Telematics::Simulate) starts every run in progress: put this one back while it can
  # still be started, so it shows Not Started.
  run = TripOccurrence.find_by!(trip_id: Trip.kept.find_by!(label: NOT_STARTED_SAMPLE).id)
  if run.started_at && run.scheduled? && run.start_closes_at > Time.current
    [ OccurrenceStopEvent, OccurrencePosition, OpsAlert ].each { it.where(occurrence_id: run.id, occurrence_date: run.date).delete_all }
    run.update_columns(started_at: nil, gps_off_at: nil, early_min: nil, late_min: nil) # rubocop:disable Rails/SkipsModelValidations
  end

  unless Trip.kept.exists?(label: NO_VEHICLE_SAMPLE)
    Trips::Save.call(trip: Trip.new(label: NO_VEHICLE_SAMPLE), user: ops, attributes: {
      kind: "ad_hoc", client_id:, title: "Site Visit (No Vehicle)", starts_on: Date.yesterday, start_time: "11:00", end_time: "11:40",
      price: 80, pax: 4, trip_value: 1, stops_attributes: stops.reverse.each_with_index.map { |s, i| s.merge(position: i, use: i.zero? ? "pu" : "do") },
      vehicle_requirements_attributes: [ { vehicle_type_id: van, count: 1 } ]
    })
  end
end
