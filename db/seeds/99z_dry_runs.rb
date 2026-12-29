# V4-D1: a Learn-the-Route dry run tomorrow on Eric Pang's bus (PD997M), copied from the East Coast to Changi Business
# Park shuttle (Create Dry Run): photos asked at the stops with none yet, done by the day after tomorrow 18:00, a note.
# Safe to run twice (skipped while that shuttle already has a dry run).
with_company("SD") do
  admin = User.find_by!(email: "ops@simpledrive.sg")
  source = Trip.kept.find_by!(label: "seed-app-eco-cbp")

  unless TripDryRun.exists?(source_trip: source)
    Trips::CreateDryRun.call(
      source: Trip.includes(Trip.shape(:stops, :vehicle_requirements, { runs: :times })).find(source.id), user: admin,
      params: { date: Date.current + 1, start_time: "10:30", vehicle_id: Vehicle.find_by!(plate: "PD997M").id, goal: "learn",
                photo_mode: "missing", due_at: (Date.current + 2).in_time_zone.change(hour: 18),
                note: "New pick-up at East Coast: take a photo of where to wait, and note where to stop safely." }
    )
  end
end

# V4-D2: a finished Record-the-Times dry run today (06:15) on Eric Pang's bus with what the Driver app sends back: a photo
# at two stops (one retaken), a note for the next driver, a missed photo ("No safe place to stop") and a note that arrived
# after Send to the Office (results_updated_at). Safe to run twice (found by its office note).
with_company("SD") do
  admin = User.find_by!(email: "ops@simpledrive.sg")
  source = Trip.kept.find_by!(label: "seed-app-eco-cbp")
  marker = "Seed: finished dry run with results."

  unless TripDryRun.exists?(note: marker)
    trip = Trips::CreateDryRun.call(
      source: Trip.includes(Trip.shape(:stops, :vehicle_requirements, { runs: :times })).find(source.id), user: admin,
      params: { date: Date.current, start_time: "06:15", vehicle_id: Vehicle.find_by!(plate: "PD997M").id, goal: "time", photo_mode: "all",
                due_at: (Date.current + 2).in_time_zone.change(hour: 18), note: marker }
    )
    eric = Driver.find_by!(name: "Eric Pang")
    occ = TripOccurrence.find_by!(trip_id: trip.id)
    dry = trip.dry_run
    stops = trip.stops.reject(&:waypoint?).sort_by(&:position)
    start = occ.starts_at
    stops.each_with_index do |s, i|
      at = start + (i * 12).minutes
      occ.stop_events.create!(company_id: occ.company_id, position: s.position, stop_name: s.name, arrived_at: at, departed_at: at + 2.minutes,
                              boarded: 0, alighted: 0, on_board: 0, source: "driver_app")
    end
    occ.update_columns(status: "completed", started_at: start - 5.minutes, ended_at: start + (stops.size * 12).minutes, driver_end: "completed", # rubocop:disable Rails/SkipsModelValidations
                       end_on_board: 0)
    done = start + (stops.size * 12 + 3).minutes
    dry.update_columns(briefed_at: start - 8.minutes, done_at: done, driver_id: eric.id, results_updated_at: done + 20.minutes) # rubocop:disable Rails/SkipsModelValidations

    photo = ->(stop, at) { dry.photos.create!(company_id: dry.company_id, trip_stop_id: stop.line_id, taken_at: at, photo: SeedFiles.open("app", "stop-sample.png")) }
    photo.(stops[0], start + 1.minute)
    photo.(stops[1], start + 13.minutes)
    DryRunPhoto.find_by!(trip_dry_run_id: dry.id, trip_stop_id: stops[1].line_id).update!(photo: SeedFiles.open("app", "stop-sample.png"), taken_at: start + 14.minutes) # a retake
    dry.stop_results.create!(company_id: dry.company_id, trip_stop_id: stops[0].line_id, note: "Wait on the left of the bus bay; the gate guard waves you in.")
    dry.stop_results.create!(company_id: dry.company_id, trip_stop_id: stops[-1].line_id, miss_reason: "nosafe", note: "Traffic light before the gate adds 3 minutes.")
    dry.stop_results.create!(company_id: dry.company_id, trip_stop_id: stops[1].line_id, note: "Arrived after Send to the Office: no stopping 07:00-09:00.")
  end
end

# V4-D3: a finished dry run copied from a School Run (Red Swastika AM 13), so "Use These Times on the School Run", Use as Stop
# Photo and Copy to Stop Note can all be tried (the two dry runs above copy a shuttle, where times are refused). Driven faster than the
# route list plans (19 min against 40); one photo, one note. Safe to run twice (found by its office note).
with_company("SD") do
  admin = User.find_by!(email: "ops@simpledrive.sg")
  source = Trip.kept.find_by!(title: "Red Swastika AM 13")
  marker = "Seed: finished School Run dry run."

  unless TripDryRun.exists?(note: marker)
    trip = Trips::CreateDryRun.call(
      source: Trip.includes(Trip.shape(:stops, :vehicle_requirements, { runs: :times })).find(source.id), user: admin,
      params: { date: Date.current, start_time: "05:30", vehicle_id: Vehicle.find_by!(plate: "PD997M").id, goal: "time", photo_mode: "all", note: marker }
    )
    eric = Driver.find_by!(name: "Eric Pang")
    occ = TripOccurrence.find_by!(trip_id: trip.id)
    dry = trip.dry_run
    stops = trip.stops.reject(&:waypoint?).sort_by(&:position)
    start = occ.starts_at
    stops.each_with_index do |s, i|
      at = start + (i * 6).minutes + (i / 2).minutes
      occ.stop_events.create!(company_id: occ.company_id, position: s.position, stop_name: s.name, arrived_at: at, departed_at: at + 1.minute,
                              boarded: 0, alighted: 0, on_board: 0, source: "driver_app")
    end
    finish = start + (stops.size * 6).minutes
    occ.update_columns(status: "completed", started_at: start - 5.minutes, ended_at: finish, driver_end: "completed", end_on_board: 0) # rubocop:disable Rails/SkipsModelValidations
    dry.update_columns(briefed_at: start - 8.minutes, done_at: finish + 2.minutes, driver_id: eric.id) # rubocop:disable Rails/SkipsModelValidations
    dry.photos.create!(company_id: dry.company_id, trip_stop_id: stops[0].line_id, taken_at: start + 1.minute, photo: SeedFiles.open("app", "stop-sample.png"))
    dry.stop_results.create!(company_id: dry.company_id, trip_stop_id: stops[1].line_id, note: "Pick up at the shelter, not the carpark: security closes the gate at 06:00.")
  end
end
