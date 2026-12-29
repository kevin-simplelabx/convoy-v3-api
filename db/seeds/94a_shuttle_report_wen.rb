# Reports > Shuttle Report QA sample (V2 E5, the HTML's rpSeedWen): Google's WEN Regular Shuttle, Lakeside MRT to the
# Google Data Centre (WEN) and back, Feb to Jul 2026, Mon to Fri (public holidays off), 5 runs each way on PD3318K. Its
# stop events come from Timothy's July 2026 report to Google (files/rp_wen_2026.json, from the HTML's
# data/rp-wen-2026.js): July as sent, Feb to Jun spread from the monthly totals. Keys "am|N|date" / "pm|N|date" = run N
# of that direction; "a" = arrival per stop in travel order ("" = passed, nobody riding), "b" = boarded at the pick-up.
# Google keeps its on-time allowance (3 min; the report as sent counted 4). Idempotent: runs with events are left alone.
with_company("SD") do
  Time.use_zone(ActsAsTenant.current_tenant.timezone) do
    admin = User.find_by!(email: "ops@simpledrive.sg")
    google = Client.kept.find_by!(name: "Google Asia Pacific")
    van = Vehicle.kept.find_by!(plate: "PD3318K")
    out_times = [ %w[07:30 07:40], %w[08:00 08:10], %w[08:20 08:30], %w[08:40 08:50], %w[09:00 09:10] ]
    back_times = [ %w[16:40 16:50], %w[17:10 17:20], %w[17:40 17:50], %w[18:10 18:20], %w[18:40 18:50] ]
    run = ->(direction, times) { times.each_with_index.map { |t, i| { direction:, position: i, times: t, slots_attributes: [ { slot_no: 1, vehicle_id: van.id } ] } } }

    unless Trip.kept.exists?(label: "seed-wen-shuttle")
      Trips::Save.call(trip: Trip.new(label: "seed-wen-shuttle"), user: admin, attributes: {
        kind: "corporate_shuttle", client_id: google.id, title: "WEN Regular Shuttle", route_label: "WEN CCK", route_color: "#C25E00", starts_on: Date.new(2026, 2, 1),
        days: [ 1, 2, 3, 4, 5 ], end_mode: "date", ends_on: Date.new(2026, 7, 31), vehicles_count: 1, shuttle_return: true,
        price_by: "all", price_basis: "trip", route_tags: "Shuttle",
        stops_attributes: [
          { position: 0, name: "Lakeside MRT Station", use: "pu", lat: 1.3442, lng: 103.7209 },
          { position: 1, name: "Google Data Centre (WEN)", use: "do", lat: 1.3196, lng: 103.6927 }
        ],
        vehicle_requirements_attributes: [ { vehicle_type_id: VehicleType.find_by!(key: "van").id, count: 1 } ],
        runs_attributes: run.(1, out_times) + run.(2, back_times),
        price_table: [ { row: "all", col: "all", amount: 60 } ]
      })
    end
    trip = Trip.kept.find_by!(label: "seed-wen-shuttle")
    Occurrences::Sync.call(trips: [ trip ], from: trip.starts_on) # Save backfills only 400 days: keep Feb 2026 once that has passed
    complete_past_runs

    days = JSON.parse(SeedFiles.open("rp_wen_2026.json").read)
    runs = TripOccurrence.completed.where(trip:).includes(:trip_run, :stop_events, :trip, trip_revision: :stops)
    added = missing = 0
    runs.each do |occ|
      next if occ.stop_events.any?

      day = days["#{occ.trip_run.direction == 1 ? 'am' : 'pm'}|#{occ.trip_run.position + 1}|#{occ.date.iso8601}"]
      next missing += 1 unless day

      stops = Occurrences::Stops.planned(occ)
      riders = day["b"].sum
      OccurrenceStopEvent.transaction do
        stops.each_with_index do |s, i|
          last = i == stops.size - 1
          planned = occ.starts_at + (s[:planned_minute] - occ.start_time).minutes
          hm = day["a"][i].presence
          if hm.nil?
            occ.stop_events.create!(company_id: occ.company_id, position: s[:position], stop_name: s[:name], skipped: true,
                                    skipped_by: "auto", skipped_at: planned)
            next
          end

          at = Time.zone.parse("#{occ.date.iso8601} #{hm}")
          occ.stop_events.create!(company_id: occ.company_id, position: s[:position], stop_name: s[:name], arrived_at: at,
                                  departed_at: last ? nil : [ at + 1.minute, planned ].max, boarded: last ? 0 : day["b"][i].to_i,
                                  alighted: last ? riders : 0)
        end
      end
      TripHistory::Punctuality.call(occ)
      added += 1
    end
    puts "  WEN Regular Shuttle: #{runs.size} runs, #{added} given stop events" \
         "#{", #{missing} with no day in the report" if missing.positive?}"
  end
  Trip.kept.where(label: "seed-wen-shuttle", route_label: nil).update_all(route_label: "WEN CCK", route_color: "#C25E00") # V3 G1
end
