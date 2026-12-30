# V9-R2 step 4: how a trip runs lives in trip_revisions since 28/12/2026 (run in production since 29/12, checked on a copy of
# it 30/12). Drops the 44 old columns of `trips` (ignored by the model since then), the Every Run From rows (now revisions) and
# the route list versions kept before revisions (Earlier Lists now come from revisions). Stops when an old table still has a
# row or a trip has no revision: nothing is lost. Irreversible.
class DropOldTripColumns < ActiveRecord::Migration[8.1]
  # TripRevision::COLUMNS on 30/12/2026 (written out: the constant may change later).
  COLUMNS = %i[
    start_time end_time hours days pax luggage_on luggage_cabin luggage_medium luggage_large luggage_extra_large luggage_oversized
    vehicles_count notes airport_direction flight_number flight_time terminal wait_minutes meet_and_greet signboard_name
    meet_and_greet_fee price price_per price_set price_basis hourly_rate trip_value trip_value_mode trip_value_rounding operator_cost
    shuttle_return shuttle_separate_return price_by trip_value_per trip_value_return direction school_time_estimated route_list_name
    route_list_imported_at flight_city operator_cost_basis operator_cost_way stop_times_set end_source
  ].freeze
  TABLES = %i[route_list_version_students route_list_version_stops route_list_versions trip_time_changes].freeze # children first

  def up
    TABLES.each do |table|
      next unless table_exists?(table)

      rows = select_value("SELECT count(*) FROM #{table}").to_i
      raise "#{table} still has #{rows} rows: they were not moved to revisions" if rows.positive?
    end
    bare = select_value("SELECT count(*) FROM trips t WHERE NOT EXISTS (SELECT 1 FROM trip_revisions r WHERE r.trip_id = t.id)").to_i
    raise "#{bare} trips have no revision" if bare.positive?

    # The model has not read or written these since V9-R2 (ignored_columns, 28/12/2026); the tables are empty (checked above).
    safety_assured do
      TABLES.each { drop_table it, if_exists: true }
      left = COLUMNS.select { column_exists?(:trips, it) }
      remove_columns :trips, *left if left.any?
    end
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
