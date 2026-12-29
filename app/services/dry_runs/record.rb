# One dry run as the Dry Runs page shows it (V4-D3): per stop the planned time against the time driven, the photo and note
# the driver sent, and what has already been used on the original trip. `dry` comes from DryRunsQuery (it carries the run's
# columns). Planned time (prototype drPlan): the stops' own times when every stop has one (School Run), moved so the first
# is the run's start; else the run's start to end shared evenly (flagged `estimated`). Waypoints are not stops here.
module DryRuns
  class Record
    ON_TIME_MIN = 2 # within 2 min of the plan counts as on time (green)

    Stop = Data.define(:stop, :number, :planned_min, :arrived_min, :departed_min, :skipped, :diff, :leg, :photo, :result, :source_stop) do
      def diff_state = diff.nil? ? nil : diff.abs <= ON_TIME_MIN ? "on_time" : diff.positive? ? "late" : "early"
      def note = result&.note
    end

    attr_reader :dry, :trip, :source, :stops, :estimated

    def initialize(dry)
      @dry = dry
      @trip = dry.trip
      @source = dry.source_trip unless dry.source_trip&.discarded?
      build
    end

    def status = dry.status_key
    def due_at = dry.due_at
    def date = dry.occurrence_date
    def estimated? = @estimated

    # Minutes driven from the first to the last stop, and planned for the same stops (nil until both ends have a time).
    def driven_minutes = stops.size > 1 && stops.first.arrived_min && stops.last.arrived_min ? stops.last.arrived_min - stops.first.arrived_min : nil
    def planned_minutes = stops.size > 1 ? stops.last.planned_min - stops.first.planned_min : nil

    def used_stop?(stop, photo: false) = photo ? stop.photo&.used_at.present? : stop.result&.note_used_at.present?
    def shuttle? = source&.corporate_shuttle? || false
    def school_run? = source&.school_run? || false

    # Time the original trip's stop has now (minutes; the first stop falls back to the trip's start), nil with no original stop.
    def current_min(row)
      found = source_stop_of(row.stop)
      found && (found.scheduled_time || (row.equal?(stops.first) ? source.start_time : nil))
    end

    # What "Use These Times" fills in: the original's first stop time plus the driven gaps (by dry run stop id). Empty until the
    # first stop is driven; a stop that was not driven is left out.
    def prefill_times
      driven = stops.select { it.arrived_min && source_stop_of(it) }
      first = driven.first
      return {} unless source && first

      base = source_stop_of(first).scheduled_time || source.start_time
      driven.to_h { [ it.stop.line_id, base + (it.arrived_min - first.arrived_min) ] }
    end

    # A stop the original trip still has (the one it was copied from).
    def source_stop_of(stop)
      found = stop.source_stop
      found if source && found && found.trip_id == source.id
    end

    private

    def build
      list = trip.stops.reject(&:waypoint?).sort_by { [ it.direction, it.position ] }
      ActiveRecord::Associations::Preloader.new(records: list, associations: { source_line: { rows: %i[photos trip_revision] } }).call
      photos = dry.photos.index_by(&:trip_stop_id)
      results = dry.stop_results.index_by(&:trip_stop_id)
      events = occurrence.stop_events.index_by(&:position)
      planned = planned_minutes_for(list)
      previous = nil
      @stops = list.each_with_index.map do |s, i|
        event = events[s.position]
        arrived = minute_of(event&.arrived_at)
        row = Stop.new(stop: s, number: i + 1, planned_min: planned[i], arrived_min: arrived, departed_min: minute_of(event&.departed_at),
                       skipped: event&.skipped || false, diff: arrived && arrived - planned[i], leg: arrived && previous && arrived - previous,
                       photo: photos[s.line_id], result: results[s.line_id], source_stop: s.source_stop)
        previous = arrived || previous
        row
      end
    end

    def occurrence = @occurrence ||= TripOccurrence.includes(:stop_events).find_by!(id: dry.occurrence_id, date: dry.occurrence_date)

    def planned_minutes_for(list)
      start = dry.occurrence_start_time
      times = list.map(&:scheduled_time)
      if list.any? && times.all?
        @estimated = false
        shift = start - times.first
        return times.map { it + shift }
      end
      @estimated = true
      length = ((dry.occurrence_end_time - start) % 1440).nonzero? || 30
      list.each_index.map { |i| list.size > 1 ? (start + (length * i / (list.size - 1.0))).round : start }
    end

    # Minutes after midnight of the run's date, so a stop after midnight counts past 1440.
    def minute_of(time) = time && ((time - dry.occurrence_date.in_time_zone) / 60).round
  end
end
