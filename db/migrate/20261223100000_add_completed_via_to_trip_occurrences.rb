# V7-R4: how a run became completed (driver | force_end | office | auto), reusing ended_at / ended_by_id (no office_done_* columns).
# Data step: runs already completed are labelled from what they carry (driver_end, ended_by_id, ended_at).
class AddCompletedViaToTripOccurrences < ActiveRecord::Migration[8.1]
  def up
    safety_assured do # not released; nullable column on the partitioned parent, one backfill UPDATE
      add_column :trip_occurrences, :completed_via, :string
      add_check_constraint :trip_occurrences, "completed_via IN ('driver', 'force_end', 'office', 'auto')", name: "trip_occurrences_completed_via"
      execute <<~SQL.squish
        UPDATE trip_occurrences SET completed_via = CASE
          WHEN driver_end = 'forced' OR ended_by_id IS NOT NULL THEN 'force_end'
          WHEN ended_at IS NOT NULL THEN 'driver'
          ELSE 'auto' END
        WHERE status = 'completed'
      SQL
    end
  end

  def down
    safety_assured { remove_column :trip_occurrences, :completed_via }
  end
end
