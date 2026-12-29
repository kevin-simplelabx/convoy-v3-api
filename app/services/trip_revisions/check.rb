# What `rake trip_revisions:check` says before and after the move to revisions (V9-R2), for the current company: problems as
# lines of text, [] when all is well. Reads only.
module TripRevisions
  class Check < ApplicationService
    def call
      [ *rows("trips without a revision", Trip.with_discarded.where.missing(:trip_revisions)),
        *rows("runs without a revision of their own trip", stray_runs),
        *rows("runs whose timing is not in their revision", lost_timings),
        *rows("Every Run From changes not turned into a revision", TripTimeChange.all) ]
    end

    private

    def rows(what, scope)
      count = scope.count
      count.zero? ? [] : [ "#{count} #{what} (first: #{scope.limit(5).pluck(:id).join(', ')})" ]
    end

    def stray_runs
      TripOccurrence.where.not(trip_id: nil)
                    .where("NOT EXISTS (SELECT 1 FROM trip_revisions r WHERE r.id = trip_occurrences.trip_revision_id AND r.trip_id = trip_occurrences.trip_id)")
    end

    def lost_timings
      TripOccurrence.visible.where.not(trip_run_id: nil)
                    .where("NOT EXISTS (SELECT 1 FROM trip_runs t WHERE t.trip_revision_id = trip_occurrences.trip_revision_id AND t.line_id = trip_occurrences.trip_run_id)")
    end
  end
end
