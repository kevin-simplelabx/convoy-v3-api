# V4-D1 (Q5): a Dry Run is a trip of kind dry_run: a driver learns a route (photos, notes) or records its times. It has no
# client (optional on New Trip), no price, no driver pay and no operator cost. Its own details live in trip_dry_runs
# (1:1); the stops asked for a photo are flagged on the dry run's own stops, which point back to the stop they were copied from.
class AddDryRuns < ActiveRecord::Migration[8.1]
  def up
    # Allowing NULL takes no table scan; the CHECK below keeps it to dry runs.
    change_column_null :trips, :client_id, true
    remove_check_constraint :trips, name: "trips_kind"
    add_check_constraint :trips, "kind IN ('ad_hoc', 'corporate_shuttle', 'airport_transfer', 'disposal', 'school_run', 'dry_run')",
                         name: "trips_kind", validate: false
    add_check_constraint :trips, "client_id IS NOT NULL OR kind = 'dry_run'", name: "trips_client_unless_dry_run", validate: false

    add_column :trip_stops, :photo_asked, :boolean, null: false, default: false

    create_table :trip_dry_runs do |t|
      t.references :company, null: false, foreign_key: true, index: false
      t.references :trip, null: false, foreign_key: true, index: { unique: true }
      t.references :source_trip, foreign_key: { to_table: :trips }
      t.string :goal, null: false, default: "learn"
      t.string :photo_mode, null: false, default: "missing"
      t.datetime :due_at
      t.text :note
      t.datetime :briefed_at
      t.datetime :done_at
      t.references :driver, foreign_key: true
      t.datetime :results_updated_at
      t.references :created_by, foreign_key: { to_table: :users }
      t.timestamps
    end
    add_index :trip_dry_runs, %i[company_id due_at]
    add_check_constraint :trip_dry_runs, "goal IN ('learn', 'time')", name: "trip_dry_runs_goal"
    add_check_constraint :trip_dry_runs, "photo_mode IN ('missing', 'all', 'none')", name: "trip_dry_runs_photo_mode"
  end

  def down
    drop_table :trip_dry_runs
    remove_column :trip_stops, :photo_asked
    remove_check_constraint :trips, name: "trips_client_unless_dry_run"
    remove_check_constraint :trips, name: "trips_kind"
    add_check_constraint :trips, "kind IN ('ad_hoc', 'corporate_shuttle', 'airport_transfer', 'disposal', 'school_run')", name: "trips_kind"
    change_column_null :trips, :client_id, false
  end
end
