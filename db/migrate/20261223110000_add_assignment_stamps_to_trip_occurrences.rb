# V7-R5: when a run got its bus (and by whom) and its driver; Assigned After Start (V7-A2) is worked out from these.
# Data step: rows with a bus / driver take their created_at (the best guess for data from before the stamps).
class AddAssignmentStampsToTripOccurrences < ActiveRecord::Migration[8.1]
  def up
    safety_assured do # not released; nullable columns on the partitioned parent, one backfill UPDATE
      add_column :trip_occurrences, :vehicle_assigned_at, :timestamptz
      add_column :trip_occurrences, :vehicle_assigned_by_id, :bigint
      add_column :trip_occurrences, :driver_assigned_at, :timestamptz
      add_foreign_key :trip_occurrences, :users, column: :vehicle_assigned_by_id # NOT VALID is not supported on a partitioned table
      execute <<~SQL.squish
        UPDATE trip_occurrences SET
          vehicle_assigned_at = CASE WHEN vehicle_id IS NOT NULL THEN created_at END,
          driver_assigned_at = CASE WHEN driver_id IS NOT NULL OR operator_driver_id IS NOT NULL OR driver_name IS NOT NULL THEN created_at END
      SQL
    end
  end

  def down
    safety_assured do
      remove_foreign_key :trip_occurrences, column: :vehicle_assigned_by_id
      remove_column :trip_occurrences, :vehicle_assigned_at
      remove_column :trip_occurrences, :vehicle_assigned_by_id
      remove_column :trip_occurrences, :driver_assigned_at
    end
  end
end
