# Driver app metrics (Company Profile, Account › Career Metrics, Employment History; API-ISSUES #38): they count a
# record's completed runs from the day the driver joined, and distance from the GPS summaries.
# - A driver never joins after their first run: a record seeded as joining later (a spare driver given runs by later
#   seeds) joins on the day of that run.
# - Every past completed run (2+ stops on the map) of a driver with a Driver app account gets GPS pings (every 30 s,
#   straight lines between the stops, started → ended in the app, else the planned times) and its summary, so Distance
#   shows a real number. The stop events other seeds wrote (94 shuttle report, 95 Siti's runs) are kept. Runs that have
#   a summary already are skipped.
phones = DriverAccount.pluck(:phone)

Company.find_each do |company|
  ActsAsTenant.with_tenant(company) do
    Time.use_zone(company.timezone) do
      [ [ Driver, :driver_id ], [ OperatorDriver, :operator_driver_id ] ].each do |klass, col|
        first = TripOccurrence.visible.where.not(col => nil).group(col).minimum(:date)
        klass.where(id: first.keys).where.not(joined_at: nil).find_each do |d|
          day = first[d.id].in_time_zone.change(hour: 6)
          d.update_columns(joined_at: day, invited_at: [ d.invited_at, day ].compact.min, responded_at: [ d.responded_at, day ].compact.min) if d.joined_at > day # rubocop:disable Rails/SkipsModelValidations
        end
      end

      drivers = Driver.where(phone: phones).ids
      operator_drivers = OperatorDriver.where(phone: phones).ids
      runs = TripOccurrence.completed.where(date: ...Date.current).where("driver_id IN (?) OR operator_driver_id IN (?)", drivers, operator_drivers)
                           .where("driver_end IS NULL OR driver_end <> 'skipped'").where.missing(:trip_summary)
                           .includes(:vehicle).order(:date, :start_time).to_a
      next if runs.empty?

      Occurrences::Partitions.ensure!(runs.first.date, runs.last.date)
      written = 0
      runs.each_with_index do |occ, n|
        stops = Occurrences::Stops.planned(occ).select { |s| s[:lat] && s[:lng] }
        next if stops.size < 2

        from = occ.started_at || occ.starts_at
        to = [ occ.ended_at || occ.ends_at, from + 5.minutes ].max
        legs = stops.each_cons(2).to_a
        steps = [ ((to - from) / 30).floor, legs.size ].max
        rows = (0..steps).map do |k|
          f = k.to_f / steps * legs.size
          a, b = legs[[ f.floor, legs.size - 1 ].min]
          t = f - [ f.floor, legs.size - 1 ].min
          { occurrence_id: occ.id, occurrence_date: occ.date, company_id: company.id, recorded_at: from + (k * 30).seconds,
            lat: a[:lat].to_f + ((b[:lat].to_f - a[:lat].to_f) * t) + (Math.sin(k + n) * 0.0002),
            lng: a[:lng].to_f + ((b[:lng].to_f - a[:lng].to_f) * t), speed_kmh: (k.zero? || k == steps ? 0 : 32 + (Math.sin((k + n) / 3.0) * 12)).round(1), heading: 90 }
        end
        OccurrencePosition.transaction do
          occ.positions.delete_all
          OccurrencePosition.insert_all!(rows)
          Telematics::Summarize.call(occ, odometer_start_km: 48_000 + ((occ.vehicle_id || 0) * 1371 % 90_000) + (n * 15))
        end
        written += 1
      end
      puts "Driver metrics (#{company.code}): GPS summaries for #{written} runs of the app drivers" if written.positive?
    end
  end
end
