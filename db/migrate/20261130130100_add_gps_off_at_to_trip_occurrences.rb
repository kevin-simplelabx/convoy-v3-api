# Started without GPS (V2 prototype 24/11/2026, task B3): when the driver chose Continue Without GPS at Start (or the
# disposal start); Ops Control raises "Started without GPS" and Trip History shows it.
class AddGpsOffAtToTripOccurrences < ActiveRecord::Migration[8.1]
  def up
    # safety_assured: the partitioned parent can't take NOT VALID constraints; the new column is NULL (quick).
    safety_assured { execute "ALTER TABLE trip_occurrences ADD COLUMN gps_off_at timestamptz" }
  end

  def down
    safety_assured { execute "ALTER TABLE trip_occurrences DROP COLUMN gps_off_at" }
  end
end
