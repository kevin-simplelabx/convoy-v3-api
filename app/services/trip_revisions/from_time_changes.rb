# V9-R2 data step (migration 20261228160400, `rake trip_revisions:from_time_changes`): Every Run From used to be a row of
# minutes in `trip_time_changes`; now it is a revision with the moved times. Each old change becomes a revision from its date,
# the stored runs from then on point at it, and the row goes. For the current company; safe to run twice (a trip with no row
# left is done). Times do not change: the runs' values are the same before and after. Returns the number of revisions made.
module TripRevisions
  class FromTimeChanges < ApplicationService
    def call
      TripTimeChange.distinct.pluck(:trip_id).sum { |id| Trip.transaction { convert(id) } }
    end

    private

    def convert(trip_id)
      Occurrences::Sync.lock!(trips: [ trip_id ])
      changes = TripTimeChange.where(trip_id:).order(:effective_from, :id).to_a
      trip = Trip.with_discarded.includes(*Trip::FULL_INCLUDES).find(trip_id)
      base = trip.trip_revisions.select(&:normal?).min_by(&:valid_from)
      made = changes.map(&:effective_from).uniq.count { |date| revision_from(date, trip, base, changes) }
      TripTimeChange.where(trip_id:).delete_all
      Occurrences::Sync.call(trips: [ trip_id ], from: Date.current) # same values: only the digests are written
      made
    end

    def revision_from(date, trip, base, changes)
      revision = Copy.call(base, valid_from: date)
      Copy.quietly { move(revision, date, changes) }
      Files.copy(revision.copied_files) if revision.copied_files.any?
      till = changes.map(&:effective_from).select { it > date }.min
      runs = TripOccurrence.where(trip_id: trip.id, date: date..)
      runs = runs.where(date: ...till) if till
      runs.update_all([ "trip_revision_id = ?, lock_version = lock_version", revision.id ])
      true
    end

    # The change that was in force on the date: a timing's own one, else the one for every timing (the latest of each day).
    def minutes(changes, date, line = nil)
      changes.select { it.effective_from <= date && (it.trip_run_id.nil? || it.trip_run_id == line) }
             .max_by { [ it.effective_from, it.trip_run_id ? 1 : 0, it.id ] }&.minutes.to_i
    end

    def move(revision, date, changes)
      by = minutes(changes, date)
      revision.runs.each do |run|
        own = minutes(changes, date, run.line_id)
        run.update_columns(start_time: run.start_time + own, end_time: run.end_time + own)
        run.times.each { it.update_columns(time: it.time + own) }
      end
      revision.stops.each { it.update_columns(scheduled_time: (it.scheduled_time + by) % 1440) if it.scheduled_time }
      revision.update_columns(start_time: revision.start_time + by, end_time: revision.end_time + by)
    end
  end
end
