# V8-R6: the run's usual start (minutes) = the trip / timetable / route time with its Every Run From changes, before the
# calendar's Changed Times / Early / Late and This Date Only. Written by the generators (in the Row, so Sync keeps it right).
# Column only: the data step runs the generators, which need the whole V8 schema, so it is the last V8 migration
# (20261226000300_backfill_usual_start_time). Null only on runs made before it.
class AddUsualStartTimeToTripOccurrences < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    add_column :trip_occurrences, :usual_start_time, :integer unless column_exists?(:trip_occurrences, :usual_start_time)
  end

  def down
    remove_column :trip_occurrences, :usual_start_time
  end
end
