# V9-R2 step 1 (3 of 4): the shape rows belong to a revision (one order of stops / timings / slots per revision instead of
# per trip), and everything outside that points at a timing or a stop points at its line (same numbers). Safe to run again
# after a stop half-way.
class PointAtTripLines < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  # Rows inside a revision go with it.
  SHAPE_TABLES = %i[trip_stops trip_runs trip_legs trip_run_groups trip_vehicle_slots trip_vehicle_requirements trip_price_cells].freeze
  # [ table, column, on_delete ]
  TO_RUN_LINE = [ [ :trip_assignment_slots, nil ], [ :trip_time_changes, nil ], [ :replacements, nil ], [ :tracking_links, nil ], [ :notice_runs, nil ],
                  [ :shuttle_usuals, :cascade ], [ :shuttle_alert_setting_runs, :cascade ] ].freeze
  TO_STOP_LINE = [ [ :shuttle_usuals, :trip_stop_id, :cascade ], [ :shuttle_stop_bells, :trip_stop_id, :cascade ], [ :dry_run_stops, :trip_stop_id, nil ],
                   [ :dry_run_photos, :trip_stop_id, nil ], [ :trip_stops, :source_stop_id, :nullify ] ].freeze
  # Unique per revision instead of per trip.
  ORDERS = { trip_stops: [ "trip_stops_order", '(trip_revision_id, direction, "position")' ],
             trip_runs: [ "trip_runs_order", '(trip_revision_id, direction, "position")' ],
             trip_vehicle_slots: [ "trip_vehicle_slots_order", "(trip_revision_id, slot_no)" ] }.freeze

  def up
    # Rows written between the data step and now (a second run fills only what is missing).
    TripRevisions::Fill.call

    SHAPE_TABLES.each do |table|
      add_index table, :trip_revision_id, algorithm: :concurrently, if_not_exists: true
      swap_key table, :trip_revision_id, :trip_revisions, nil, drop: false
      not_null table, :trip_revision_id
    end
    { trip_stops: :trip_stop_lines, trip_runs: :trip_run_lines }.each do |table, lines|
      add_index table, :line_id, algorithm: :concurrently, if_not_exists: true
      add_index table, %i[trip_revision_id line_id], unique: true, algorithm: :concurrently, if_not_exists: true
      swap_key table, :line_id, lines, nil, drop: false
      not_null table, :line_id
    end
    TO_RUN_LINE.each { |table, on_delete| swap_key table, :trip_run_id, :trip_run_lines, on_delete }
    TO_STOP_LINE.each { |table, column, on_delete| swap_key table, column, :trip_stop_lines, on_delete }

    # Short locks: these tables have a few hundred rows; trip_occurrences checks one small table (16,000 rows: under 0.1 s).
    safety_assured do
      transaction do
        ORDERS.each do |table, (name, columns)|
          execute "ALTER TABLE #{table} DROP CONSTRAINT IF EXISTS #{name}"
          execute "ALTER TABLE #{table} ADD CONSTRAINT #{name} UNIQUE #{columns} DEFERRABLE INITIALLY DEFERRED"
        end
        remove_index :trip_legs, name: "index_trip_legs_on_trip_id_and_kind", if_exists: true
        add_index :trip_legs, :trip_id, if_not_exists: true
        add_index :trip_legs, %i[trip_revision_id kind], unique: true, if_not_exists: true
        remove_index :trip_vehicle_requirements, name: "index_trip_vehicle_requirements_on_trip_id_and_vehicle_type_id", if_exists: true
        add_index :trip_vehicle_requirements, %i[trip_revision_id vehicle_type_id], unique: true, if_not_exists: true
        remove_index :trip_price_cells, name: "index_trip_price_cells_one_per_cell", if_exists: true
        add_index :trip_price_cells, "trip_revision_id, COALESCE(direction, 0), COALESCE(trip_run_id, 0::bigint), COALESCE(slot_no, 0)",
                  unique: true, name: "index_trip_price_cells_one_per_cell"
        execute "ALTER TABLE trip_occurrences DROP CONSTRAINT IF EXISTS trip_occurrences_trip_run_id_fkey"
        execute "ALTER TABLE trip_occurrences ADD CONSTRAINT trip_occurrences_trip_run_id_fkey " \
                "FOREIGN KEY (trip_run_id) REFERENCES trip_run_lines(id) ON DELETE SET NULL"
      end
    end
  end

  def down
    raise ActiveRecord::IrreversibleMigration, "Run `rake trip_revisions:copy_back` (while every trip has one revision), then deploy the version before"
  end

  private

  def swap_key(table, column, to_table, on_delete, drop: true)
    if drop
      foreign_keys(table).select { it.column == column.to_s && it.to_table != to_table.to_s }.each { remove_foreign_key table, name: it.name }
    end
    add_foreign_key table, to_table, column:, on_delete:, validate: false unless foreign_key_exists?(table, to_table, column:)
    validate_foreign_key(table, to_table, column:)
  end

  # NOT NULL from a validated check, so the table is not scanned under a lock.
  def not_null(table, column)
    return unless columns(table).find { it.name == column.to_s }.null

    name = "#{table}_#{column}_present"
    add_check_constraint table, "#{column} IS NOT NULL", name:, validate: false, if_not_exists: true
    validate_check_constraint(table, name:)
    change_column_null table, column, false
    remove_check_constraint(table, name:)
  end
end
