# V8-C2 (Ad Hoc / Charter): `stop_times_set` = Set times at each stop is on; `end_source` = where the end time came from:
# set (the drop-off time the user set), road (road time + boarding) or guess (rough guess: a stop is not on the map).
# Data step: an Ad Hoc trip with a time at any way-there stop has stop times on; with a time at its drop-off the end is
# `set`. Other old trips keep end_source empty (not known). Safe to run twice.
class AddStopTimesSetAndEndSourceToTrips < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    add_column :trips, :stop_times_set, :boolean, default: false, null: false, if_not_exists: true
    add_column :trips, :end_source, :string, if_not_exists: true
    unless check_constraint_exists?(:trips, name: "trips_end_source")
      add_check_constraint :trips, "end_source IN ('set', 'road', 'guess')", name: "trips_end_source", validate: false
      validate_check_constraint :trips, name: "trips_end_source"
    end

    safety_assured do
      execute <<~SQL.squish
        UPDATE trips SET stop_times_set = true
        WHERE kind = 'ad_hoc' AND stop_times_set = false
          AND EXISTS (SELECT 1 FROM trip_stops s WHERE s.trip_id = trips.id AND s.direction = 1 AND s.scheduled_time IS NOT NULL)
      SQL
      execute <<~SQL.squish
        UPDATE trips SET end_source = 'set'
        WHERE kind = 'ad_hoc' AND end_source IS NULL
          AND (SELECT s.scheduled_time FROM trip_stops s WHERE s.trip_id = trips.id AND s.direction = 1
               ORDER BY s.position DESC LIMIT 1) IS NOT NULL
          AND (SELECT count(*) FROM trip_stops s WHERE s.trip_id = trips.id AND s.direction = 1) > 1
      SQL
    end
  end

  def down
    remove_check_constraint :trips, name: "trips_end_source", if_exists: true
    remove_column :trips, :end_source
    remove_column :trips, :stop_times_set
  end
end
