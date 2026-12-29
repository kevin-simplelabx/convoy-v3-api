# The days of one route as a rider sees them: service, no service (a public holiday or the client's day off = a skipped
# occurrence, else a day the trip does not run) or changed times (the day's runs start earlier / later than the timing, from
# the calendar or This Date Only), and which runs have another bus, a relief driver, a new time or are cancelled.
# V8-A4: `time_changes` = what changes for that day only, per direction, for the banner, the route list line and the alerts:
#   [{ direction, name, minutes (every running bus of that direction moves the same, else nil), runs [{ run_id, usual_time, time,
#      minutes }] (moved runs, in the order of the new times), cancelled [{ run_id, usual_time, time }] (by usual time) }]
# The usual time is `trip_occurrences.usual_start_time` (V8-R6); one entry per timing (its first bus).
#   Days.new(trip, from, to).day(date) -> Day
#   Days.batch(trips, from, to, resume_days: 0) -> { trip_id => Days } (one query for a list of routes)
# Reads occurrences once for the range (+ 14 days to find "Service resumes"). Run inside the company.
module ConvoyApp
  module Shuttles
    class Days
      Day = Data.define(:date, :state, :reason, :resumes_on, :shifts, :changes, :time_changes) do
        # The change of one timing that day: { run_id, usual_time, time, minutes } (moved), { run_id, usual_time, time, cancelled: true }, or nil.
        def time_change_of(run_id)
          time_changes.each do |d|
            found = d[:runs].find { it[:run_id] == run_id } and return found
            found = d[:cancelled].find { it[:run_id] == run_id } and return found.merge(cancelled: true)
          end
          nil
        end
      end

      attr_reader :occurrences

      def self.rows(trip_ids, from, to)
        TripOccurrence.where(trip_id: trip_ids, date: from..to).where.not(status: "removed").includes(:replacement, :school_route, :vehicle)
                      .order(:date, :starts_at, :slot_no, :part)
      end

      def self.batch(trips, from, to, resume_days: RESUME_DAYS)
        rows = rows(trips.map(&:id), from, to + resume_days).to_a.group_by(&:trip_id)
        trips.to_h { [ it.id, new(it, from, to, rows: rows[it.id] || [], resume_days:) ] }
      end

      def initialize(trip, from, to, rows: nil, resume_days: RESUME_DAYS)
        @trip = trip
        @from = from
        @to = to
        @resume_days = resume_days
        rows ||= self.class.rows(trip.id, from, to + resume_days).to_a
        rows.each { it.read_from(trip) } # the route as loaded, each run by its own revision; not read again per run
        @by_date = rows.group_by(&:date)
        @occurrences = @by_date
      end

      def day(date)
        rows = @by_date[date] || []
        live = rows.reject(&:skipped?)
        return off(date, rows) if live.empty?

        shifts = live.filter_map { |o| shift = o.start_time - usual_start(o) and shift.nonzero? && { direction: o.trip_run.direction, minutes: shift } }.uniq
        changes = live.filter_map { |o| change(o)&.dig(:kind) }.uniq
        Day.new(date:, state: shifts.any? ? "changed" : "service", reason: nil, resumes_on: nil, shifts:, changes:, time_changes: time_changes(live))
      end

      def strip(from = @from, count = STRIP_DAYS) = (from...(from + count)).map { day(it) }

      # A day the route normally runs (its weekdays, from its first day). Weekends and other days it never runs are not a
      # "change" (V3 H1: no notice, no dot).
      def run_day?(date) = @trip.days_on(date).include?(date.wday) && date >= @trip.starts_on

      # The first run day in `count` days from `from` with no service, changed times or a changed run (another bus, relief
      # driver, cancelled), or nil: the Your Shuttles card line, the route page's "Next change" banner.
      def next_change(from, count = NEXT_CHANGE_DAYS)
        (from...(from + count)).each do |date|
          next unless run_day?(date)

          found = day(date)
          return found if found.state != "service" || found.changes.any?
        end
        nil
      end

      # The occurrences of a date that run (not skipped).
      def runs_on(date) = (@by_date[date] || []).reject(&:skipped?)

      def change(occ)
        trip, runs = shape(occ.trip_revision_id) { @trip.as_run(occ) }
        run = runs[occ.trip_run_id]
        Change.of(occ, trip:, regular_vehicle_id: Occurrences::Regular.vehicle_id(trip, run, occ.slot_no, occ.date))
      end

      # The time a run would have had with no calendar or one-day change (V8-R6; the timetable time for a row without one).
      def usual_start(occ) = occ.usual_start_time || occ.trip_run.start_time

      private

      # The route as one of its revisions has it, with its timings by id: asked for every bus of the range.
      def shape(revision_id) = (@shapes ||= {})[revision_id] ||= yield.then { |trip| [ trip, trip.runs.index_by(&:line_id) ] }

      def off(date, rows)
        Day.new(date:, state: "no_service", reason: reason(date, rows), resumes_on: resumes_on(date), shifts: [], changes: [], time_changes: [])
      end

      # Per direction (Morning first): the timings that run at another time and the ones cancelled that day.
      def time_changes(live)
        timings = live.group_by(&:trip_run_id).filter_map do |run_id, occs|
          first = occs.min_by { [ it.starts_at, it.slot_no, it.part ] }
          run = run_id && first.trip_run or next
          { run:, usual: usual_start(first), time: first.start_time, cancelled: occs.all?(&:cancelled?) }
        end
        timings.group_by { it[:run].direction }.sort.filter_map do |direction, list|
          running = list.reject { it[:cancelled] }
          moved = running.select { it[:time] != it[:usual] }
          cancelled = list.select { it[:cancelled] }
          next if moved.empty? && cancelled.empty?

          shifts = moved.map { it[:time] - it[:usual] }.uniq
          { direction:, name: DIRECTIONS[direction], minutes: moved.size == running.size && shifts.one? ? shifts.first : nil,
            runs: moved.sort_by { [ it[:time], it[:run].position ] }.map { { run_id: it[:run].line_id, usual_time: Clock.hm(it[:usual]), time: Clock.hm(it[:time]), minutes: it[:time] - it[:usual] } },
            cancelled: cancelled.sort_by { [ it[:usual], it[:run].position ] }.map { { run_id: it[:run].line_id, usual_time: Clock.hm(it[:usual]), time: Clock.hm(it[:time]) } } }
        end
      end

      def reason(date, rows)
        skipped = rows.find(&:skipped?)
        return skipped.skip_reason.presence || "No service" if skipped
        return "Not running yet" if date < @trip.starts_on
        return "Service ended" if @trip.ends_on && date > @trip.ends_on

        @trip.days_on(date).include?(date.wday) ? "No service" : (date.saturday? || date.sunday? ? "Weekend" : "Not a service day")
      end

      # The first day after with a run, within RESUME_DAYS (nil when none yet).
      def resumes_on(date)
        (1..RESUME_DAYS).map { date + it }.find { |d| d <= @to + @resume_days && runs_on(d).any? }
      end
    end
  end
end
