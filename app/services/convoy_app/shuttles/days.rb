# The days of one route as a rider sees them: service, no service (a public holiday or the client's day off = a skipped
# occurrence, else a day the trip does not run) or changed times (the day's runs start earlier / later than the timing, from
# the calendar or an Every Run From Today change), and which runs have another bus, a relief driver or are cancelled.
#   Days.new(trip, from, to).day(date) -> Day
#   Days.batch(trips, from, to, resume_days: 0) -> { trip_id => Days } (one query for a list of routes)
# Reads occurrences once for the range (+ 14 days to find "Service resumes"). Run inside the company.
module ConvoyApp
  module Shuttles
    class Days
      Day = Data.define(:date, :state, :reason, :resumes_on, :shifts, :changes)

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
        @runs = trip.runs.index_by(&:id)
        rows ||= self.class.rows(trip.id, from, to + resume_days).to_a
        rows.each do |occ| # the route as loaded (stops, runs and their times), not read again per run
          occ.association(:trip).inversed_from(trip)
          occ.association(:trip_run).inversed_from(@runs[occ.trip_run_id]) if occ.trip_run_id
        end
        @by_date = rows.group_by(&:date)
        @occurrences = @by_date
      end

      def day(date)
        rows = @by_date[date] || []
        live = rows.reject(&:skipped?)
        return off(date, rows) if live.empty?

        shifts = live.filter_map { |o| shift = o.start_time - @runs[o.trip_run_id].start_time and shift.nonzero? && { direction: @runs[o.trip_run_id].direction, minutes: shift } }.uniq
        changes = live.filter_map { |o| change(o)&.dig(:kind) }.uniq
        Day.new(date:, state: shifts.any? ? "changed" : "service", reason: nil, resumes_on: nil, shifts:, changes:)
      end

      def strip(from = @from, count = STRIP_DAYS) = (from...(from + count)).map { day(it) }

      # A day the route normally runs (its weekdays, from its first day). Weekends and other days it never runs are not a
      # "change" (V3 H1: no notice, no dot).
      def run_day?(date) = @trip.days.include?(date.wday) && date >= @trip.starts_on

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
        run = @runs[occ.trip_run_id]
        Change.of(occ, trip: @trip, regular_vehicle_id: Occurrences::Regular.vehicle_id(@trip, run, occ.slot_no, occ.date))
      end

      private

      def off(date, rows)
        Day.new(date:, state: "no_service", reason: reason(date, rows), resumes_on: resumes_on(date), shifts: [], changes: [])
      end

      def reason(date, rows)
        skipped = rows.find(&:skipped?)
        return skipped.skip_reason.presence || "No service" if skipped
        return "Not running yet" if date < @trip.starts_on
        return "Service ended" if @trip.ends_on && date > @trip.ends_on

        @trip.days.include?(date.wday) ? "No service" : (date.saturday? || date.sunday? ? "Weekend" : "Not a service day")
      end

      # The first day after with a run, within RESUME_DAYS (nil when none yet).
      def resumes_on(date)
        (1..RESUME_DAYS).map { date + it }.find { |d| d <= @to + @resume_days && runs_on(d).any? }
      end
    end
  end
end
