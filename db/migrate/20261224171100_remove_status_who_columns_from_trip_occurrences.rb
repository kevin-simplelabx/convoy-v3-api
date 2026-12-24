# V8-R2: who cancelled a run / ended it lives in occurrence_status_changes now (backfilled by the migration before), and
# missed_at is always the start + 120 min (TripOccurrence#missed_at works it out). The user chose to drop them in the same
# release (2026-12-24). The model ignores them, so a process still running the old column list does not write them.
class RemoveStatusWhoColumnsFromTripOccurrences < ActiveRecord::Migration[8.1]
  def up
    safety_assured do
      # Backfilled first (migration 20261224171000); nothing reads them any more.
      remove_column :trip_occurrences, :cancelled_by_id
      remove_column :trip_occurrences, :ended_by_id
      remove_column :trip_occurrences, :missed_at
    end
  end

  def down
    add_column :trip_occurrences, :cancelled_by_id, :bigint
    add_column :trip_occurrences, :ended_by_id, :bigint
    add_column :trip_occurrences, :missed_at, :timestamptz
    add_foreign_key :trip_occurrences, :users, column: :cancelled_by_id, name: "trip_occurrences_cancelled_by_id_fkey"
    add_foreign_key :trip_occurrences, :users, column: :ended_by_id, name: "trip_occurrences_ended_by_id_fkey", on_delete: :nullify
  end
end
