# V4-D2: what the Driver app sends back from a dry run: one photo per stop (a retake replaces it) and one note / missed-photo
# reason per stop. used_at / note_used_at are filled by the Dry Runs page (V4-D3) when the office uses the result.
class AddDryRunResults < ActiveRecord::Migration[8.1]
  def change
    create_table :dry_run_photos do |t|
      t.references :company, null: false, foreign_key: true
      t.references :trip_dry_run, null: false, foreign_key: true, index: false
      t.references :trip_stop, null: false, foreign_key: true
      t.string :photo, null: false
      t.datetime :taken_at, null: false
      t.datetime :used_at
      t.timestamps
    end
    add_index :dry_run_photos, %i[trip_dry_run_id trip_stop_id], unique: true

    create_table :dry_run_stops do |t|
      t.references :company, null: false, foreign_key: true
      t.references :trip_dry_run, null: false, foreign_key: true, index: false
      t.references :trip_stop, null: false, foreign_key: true
      t.text :note
      t.string :miss_reason
      t.datetime :note_used_at
      t.timestamps
    end
    add_index :dry_run_stops, %i[trip_dry_run_id trip_stop_id], unique: true
    add_check_constraint :dry_run_stops, "miss_reason IN ('nosafe', 'blocked', 'other')", name: "dry_run_stops_miss_reason"
  end
end
