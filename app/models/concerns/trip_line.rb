# A line (TripRunLine, TripStopLine): the row to show for it on a date. Preload `rows: :trip_revision` for lists.
module TripLine
  extend ActiveSupport::Concern

  # The row of the revision in force on the date (never a one-day change); a timing / stop that is not in
  # that revision gives the nearest one that had it, so an old notice or link still has a name and a time.
  def row_on(date = Date.current)
    kept = rows.to_a
    return kept.first if kept.size < 2

    TripRevision.in_force(kept, date, &:trip_revision)
  end
end
