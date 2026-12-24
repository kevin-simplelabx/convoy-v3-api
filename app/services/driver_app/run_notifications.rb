# Bell lines for drivers when their trips change, for runs today and tomorrow that have not started (the Drive tabs;
# further out the run shows as New when opened). Sync collects what it inserted, changed and removed, then `flush`:
#   a run that gains a driver       → run_assigned to them
#   a run that loses its driver     → run_unassigned (another driver took it) to the old one
#   a new time or bus, same driver  → run_changed
#   a run no longer planned         → run_removed
# A driver who gains a recurring trip (runs on 2+ dates in one write, none held before) gets one run_assigned line for the
# whole series instead, opening its first run, also when that run is after tomorrow.
# Office cancel / restore (trip.cancelled / trip.restored, V8-A3), a one-date time change (time_changed, any date in the
# horizon) and a new bus from a time (vehicle switch) are class methods. A cancelled run is moved or re-timed silently:
# no line until it is restored (V8-A3).
# Bus / driver changes on runs starting soon are also passed to Bookings::BusEmails (Bus Details E17, then E11; V8-B4).
module DriverApp
  class RunNotifications
    DRIVER = %i[driver_id operator_driver_id].freeze

    def initialize(now: Time.current)
      @now = now
      @changes = []
      @bus = []
    end

    def self.window?(date, starts_at, now = Time.current) = date.between?(now.to_date, now.to_date + 1) && starts_at > now

    def inserted(company_id, ids_and_rows)
      ids_and_rows.each do |id, row|
        @bus << { id:, date: row.date, before: nil } if row.trip_id && row.vehicle_id && !row.skip_reason && Bookings::BusEmails.watch?(row.starts_at, @now)
        next if row.skip_reason || row.starts_at <= @now || !(row.driver_id || row.operator_driver_id)

        window = self.class.window?(row.date, row.starts_at, @now)
        @changes << { company_id:, id:, date: row.date, after: pick(row.to_h), trip_id: row.trip_id, window: } if window || row.trip_id
      end
    end

    def updated(occ, attrs) = changed(occ, occ.attributes.symbolize_keys, attrs)

    # A run's driver, time or bus before and after a change.
    def changed(occ, before, after)
      return if occ.cancelled?

      bus_changed(occ, before, after)
      window = self.class.window?(occ.date, after[:starts_at], @now)
      gained = occ.trip_id && after[:starts_at] > @now && before.values_at(*DRIVER) != after.values_at(*DRIVER)
      return unless window || gained

      @changes << { company_id: occ.company_id, id: occ.id, date: occ.date, before: pick(before), after: pick(after), trip_id: occ.trip_id, window: }
    end

    def removed(occ)
      return unless self.class.window?(occ.date, occ.starts_at, @now) && (occ.driver_id || occ.operator_driver_id)

      @changes << { company_id: occ.company_id, id: occ.id, date: occ.date, before: pick(occ.attributes.symbolize_keys), window: true,
                    source: occ.slice(:trip_id, :school_route_id, :trip_label), gone: true }
    end

    def flush
      Bookings::BusEmails.after_change(@bus)
      @bus = []
      return if @changes.empty?

      series = new_series
      wanted = @changes.select { it[:window] && !it[:gone] } + series.values.map(&:first)
      runs = TripOccurrence.where(id: wanted.map { it[:id] }).includes(:trip, :vehicle, school_route: { plan: :school }).index_by(&:id)
      titles = removed_titles
      covered = series.values.flatten.to_set(&:object_id)
      rows = series_lines(series, runs) + @changes.select { it[:window] }.flat_map do |c|
        title = c[:gone] ? titles[c[:source].values_at("trip_id", "school_route_id")] || c[:source]["trip_label"] : nil
        lines(c.merge(title:, in_series: covered.include?(c.object_id)), runs[c[:id]])
      end
      return if rows.empty?

      ids = DriverNotification.insert_all!(rows, returning: :id).rows.flatten
      Realtime.notifications_changed(rows)
      Push.later("driver", ids)
    end

    # The office cancelled a run (trip.cancelled), or brought it back (trip.restored, to the driver it has now). Never the
    # reason or a fee.
    def self.cancelled(occ) = cancel_line(occ, "trip.cancelled", "Trip cancelled", "was cancelled")
    def self.restored(occ) = cancel_line(occ, "trip.restored", "Trip back on", "is back on")

    def self.cancel_line(occ, kind, title, text)
      return unless window?(occ.date, occ.starts_at) && (occ.driver_id || occ.operator_driver_id)

      DriverNotification.create!(company_id: occ.company_id, driver_id: occ.driver_id, operator_driver_id: occ.operator_driver_id,
                                 kind:, title:, body: "#{title_of(occ)} #{when_text(occ)} #{text}.", occurrence_id: occ.id, occurrence_date: occ.date)
    end

    # This Date Only (V5-A2): "Time changed: Thu 24 Dec" for any run in the horizon that has a driver, opening the run.
    # The Why is the note saved at send time (a note added later is not in a push already sent).
    def self.time_changed(occ, change)
      return if occ.cancelled? || !(occ.driver_id || occ.operator_driver_id)

      why = change.note.present? ? " Why: #{change.note}" : ""
      DriverNotification.create!(company_id: occ.company_id, driver_id: occ.driver_id, operator_driver_id: occ.operator_driver_id,
                                 kind: "time_changed", title: "Time changed: #{occ.date.strftime('%a %-d %b')}",
                                 body: "#{title_of(occ)} now starts at #{occ.start_time_hm} instead of #{occ.usual_start_time_hm}.#{why}",
                                 occurrence_id: occ.id, occurrence_date: occ.date)
    end

    # A default driver entry that gives the driver a bus from today on (V4-A3). One line, also for a switch later today or
    # tomorrow (it replaces the old vehicle_switch line). `first`: the driver had no default bus before this entry.
    def self.vehicle_assigned(entry, now: Time.current)
      return unless entry.driver_id && entry.starts_on >= now.to_date

      held = VehicleDriverSchedule.current_at(now.to_date, (now.hour * 60) + now.min).where(driver_id: entry.driver_id).where.not(id: entry.id)
      plate = entry.vehicle.plate
      DriverNotification.create!(company_id: entry.company_id, driver_id: entry.driver_id, kind: "vehicle_assigned", title: "Vehicle assigned: #{plate}",
                                 body: "From #{vehicle_from_text(entry, now)}. Take it over before your first trip: walk around it, check it and take the photos the app asks for.",
                                 vehicle_id: entry.vehicle_id, first_vehicle: held.none?)
    end

    def self.vehicle_from_text(entry, now)
      day = case entry.starts_on when now.to_date then "today" when now.to_date + 1 then "tomorrow" else entry.starts_on.strftime("%a %-d %b") end
      entry.start_time.positive? ? "#{entry.start_time_hm} #{day}" : day
    end

    def self.title_of(occ) = occ.school_route&.title || occ.trip&.title || occ.trip_label

    def self.when_text(occ)
      day = if occ.date == Date.current then "today" elsif occ.date == Date.current + 1 then "tomorrow" else occ.date.strftime("%a %-d %b") end
      "#{day}, #{occ.start_time_hm}"
    end

    private

    def pick(h) = h.slice(:driver_id, :operator_driver_id, :starts_at, :vehicle_id, :replacement_id)

    BUS = %i[vehicle_id driver_id operator_driver_id].freeze

    def bus_changed(occ, before, after)
      return unless occ.trip_id && Bookings::BusEmails.watch?(after[:starts_at], @now) && before.values_at(*BUS) != after.values_at(*BUS)

      @bus << { id: occ.id, date: occ.date, before: before.slice(*BUS) }
    end

    # [driver_id, operator_driver_id, trip_id] => that driver's new runs (first run first), for recurring trips they did not
    # have. A replacement is temporary cover, not a series.
    def new_series
      gained = @changes.select do |c|
        c[:trip_id] && !c[:gone] && !c[:after][:replacement_id] && c[:after].values_at(*DRIVER).any? &&
          c[:before]&.values_at(*DRIVER) != c[:after].values_at(*DRIVER)
      end
      groups = gained.group_by { [ *it[:after].values_at(*DRIVER), it[:trip_id] ] }.select { |_, cs| cs.uniq { it[:date] }.size > 1 }
      return groups if groups.empty?

      trips = Trip.where(id: groups.keys.map(&:last)).index_by(&:id)
      held = TripOccurrence.visible.where(trip_id: trips.keys, starts_at: @now..).where.not(id: @changes.map { it[:id] })
                           .distinct.pluck(:driver_id, :operator_driver_id, :trip_id).to_set
      groups.select { |key, _| Runs.repeat(trips[key.last]) && !held.include?(key) }
            .transform_values { |cs| cs.sort_by { it[:after][:starts_at] } }
    end

    def series_lines(series, runs)
      companies = Company.where(id: series.values.map { it.first[:company_id] }).index_by(&:id)
      series.map do |_, changes|
        first = changes.first
        occ = runs.fetch(first[:id])
        company = companies.fetch(first[:company_id])
        body = "#{self.class.title_of(occ)}. First trip #{Runs.date_text(occ.date, company)}, #{occ.start_time_hm}. " \
               "#{Runs.repeat_text(Runs.repeat(occ.trip), company)}."
        line(first[:after], "run_assigned", "New recurring trip", body, first)
      end
    end

    # [trip_id, school_route_id] => title, for runs that are gone (loaded together).
    def removed_titles
      sources = @changes.select { it[:gone] }.map { it[:source] }
      trips = Trip.with_discarded.where(id: sources.filter_map { it["trip_id"] }).pluck(:id, :title).to_h { |id, t| [ [ id, nil ], t ] }
      routes = SchoolRoute.where(id: sources.filter_map { it["school_route_id"] }).includes(plan: :school).to_h { [ [ nil, it.id ], it.title ] }
      trips.merge(routes)
    end

    def lines(change, occ)
      before = change[:before] || {}
      after = change[:after] || {}
      title = change[:title] || self.class.title_of(occ)
      at = occ ? self.class.when_text(occ) : nil
      was = before.slice(*DRIVER).compact
      now = after.slice(*DRIVER).compact
      out = []
      if change[:gone]
        out << line(was, "run_removed", "Trip removed", "#{title} on #{at_text(change, before)} is no longer planned.", change)
      elsif was != now
        out << line(now, "run_assigned", "New trip assigned", "#{title} on #{at}. Open it to see the stops.", change) if now.any? && !change[:in_series]
        out << line(was, "run_unassigned", "Trip given to another driver", "#{title} on #{at} is now driven by another driver.", change) if was.any?
      elsif now.any? && (before[:starts_at] != after[:starts_at] || before[:vehicle_id] != after[:vehicle_id])
        what = before[:starts_at] == after[:starts_at] ? "is now on #{occ.vehicle&.plate}" : "now starts at #{occ.start_time_hm}"
        out << line(now, "run_changed", "Trip changed", "#{title} on #{at} #{what}.", change)
      end
      out.compact
    end

    def at_text(change, before) = "#{change[:date] == @now.to_date ? 'today' : 'tomorrow'}, #{before[:starts_at]&.in_time_zone&.strftime('%H:%M')}"

    def line(member, kind, title, body, change)
      return if member.empty?

      { company_id: change[:company_id], driver_id: member[:driver_id],
        operator_driver_id: member[:operator_driver_id], kind:, title:, body:, occurrence_id: change[:id], occurrence_date: change[:date],
        created_at: @now, updated_at: @now }
    end
  end
end
