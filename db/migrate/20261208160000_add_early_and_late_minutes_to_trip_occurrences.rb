# Start Trip Early / late start (V3 I1, I2, G3): minutes between the driver's Start and Point 1's planned time. early_min =
# started before it (over 60 = Start Trip Early, which raises the Ops Control "early" Info alert), late_min = after it. NULL = on time
# or not started (disposals keep their own figures on the disposal).
class AddEarlyAndLateMinutesToTripOccurrences < ActiveRecord::Migration[8.1]
  def up
    # safety_assured: the partitioned parent can't take NOT VALID constraints; the new columns are NULL (quick).
    safety_assured { execute "ALTER TABLE trip_occurrences ADD COLUMN early_min integer, ADD COLUMN late_min integer" }
  end

  def down
    safety_assured { execute "ALTER TABLE trip_occurrences DROP COLUMN early_min, DROP COLUMN late_min" }
  end
end
