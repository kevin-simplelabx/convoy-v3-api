# Standby at the first pick-up point (V2 prototype 27/11/2026, task B7): a standby can be "At the First Pick-up Point"
# (`same`, only the minutes, no place) instead of a place. The Driver app records the separate standby (B8): arrived,
# left (Go to Point 1) and skipped, on the run.
class AddStandbySame < ActiveRecord::Migration[8.1]
  def up
    add_column :trip_standbys, :same, :boolean, default: false, null: false
    add_column :booking_trip_standbys, :same, :boolean, default: false, null: false
    change_column_null :trip_standbys, :location, true
    change_column_null :booking_trip_standbys, :location, true
    add_check_constraint :trip_standbys, "same OR location IS NOT NULL", name: "trip_standbys_place", validate: false
    add_check_constraint :booking_trip_standbys, "same OR location IS NOT NULL", name: "booking_trip_standbys_place", validate: false

    # safety_assured: the partitioned parent can't take NOT VALID constraints; new columns are NULL (quick).
    safety_assured do
      execute <<~SQL
        ALTER TABLE trip_occurrences
          ADD COLUMN standby_arrived_at timestamptz,
          ADD COLUMN standby_left_at timestamptz,
          ADD COLUMN standby_skipped_at timestamptz
      SQL
    end
  end

  def down
    safety_assured do
      execute "ALTER TABLE trip_occurrences DROP COLUMN standby_arrived_at, DROP COLUMN standby_left_at, DROP COLUMN standby_skipped_at"
    end
    remove_check_constraint :booking_trip_standbys, name: "booking_trip_standbys_place"
    remove_check_constraint :trip_standbys, name: "trip_standbys_place"
    change_column_null :booking_trip_standbys, :location, false
    change_column_null :trip_standbys, :location, false
    remove_column :booking_trip_standbys, :same
    remove_column :trip_standbys, :same
  end
end
