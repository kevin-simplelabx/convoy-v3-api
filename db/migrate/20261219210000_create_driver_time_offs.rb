# V5-B1 (Q6): Driver Time Off on the Scheduler. A period a driver is away (Medical Appointment or Personal Matters for some
# hours; Leave AM / PM / Whole Day, Whole Day over a date range). It follows the driver, not a bus: the Scheduler draws it
# on every bus the driver drives that day (default driver schedule + replacements naming the driver). Runs are never moved
# or blocked; the office marks Keep per run (by occurrence identity, no FK to the partitioned trip_occurrences).
# driver_id / operator_driver_id: exactly one (own drivers only for now; operator drivers later without a migration).
class CreateDriverTimeOffs < ActiveRecord::Migration[8.1]
  def change
    create_table :driver_time_offs do |t|
      t.references :company, null: false, foreign_key: true
      t.references :driver, foreign_key: { on_delete: :cascade }, index: false
      t.references :operator_driver, foreign_key: { on_delete: :cascade }, index: false
      t.string :kind, null: false
      t.date :starts_on, null: false
      t.date :ends_on, null: false
      t.integer :start_time
      t.integer :end_time
      t.text :note
      t.integer :files_count, null: false, default: 0
      t.references :created_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.timestamps
    end
    add_index :driver_time_offs, %i[company_id starts_on ends_on]
    add_index :driver_time_offs, %i[driver_id starts_on], where: "driver_id IS NOT NULL"
    add_index :driver_time_offs, %i[operator_driver_id starts_on], where: "operator_driver_id IS NOT NULL"
    add_check_constraint :driver_time_offs, "num_nonnulls(driver_id, operator_driver_id) = 1", name: "driver_time_offs_one_driver"
    add_check_constraint :driver_time_offs, "kind IN ('medical', 'personal', 'leave_am', 'leave_pm', 'leave_day')", name: "driver_time_offs_kind"
    add_check_constraint :driver_time_offs, "ends_on >= starts_on AND (kind = 'leave_day' OR ends_on = starts_on)", name: "driver_time_offs_dates"
    # Times only for Medical / Personal (leave kinds have fixed times), same day, end after start.
    add_check_constraint :driver_time_offs,
                         "CASE WHEN kind IN ('medical', 'personal') THEN start_time >= 0 AND end_time > start_time AND end_time <= 1439 " \
                         "ELSE start_time IS NULL AND end_time IS NULL END",
                         name: "driver_time_offs_times"
    add_check_constraint :driver_time_offs, "char_length(note) <= 500", name: "driver_time_offs_note_length"

    create_table :driver_time_off_files do |t|
      t.references :company, null: false, foreign_key: true
      t.references :driver_time_off, null: false, foreign_key: { on_delete: :cascade }
      t.string :file, null: false
      t.references :uploaded_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.timestamps
    end

    create_table :driver_time_off_keeps do |t|
      t.references :company, null: false, foreign_key: true
      t.references :driver_time_off, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.bigint :occurrence_id, null: false
      t.date :occurrence_date, null: false
      t.references :kept_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.timestamps
    end
    add_index :driver_time_off_keeps, %i[driver_time_off_id occurrence_id occurrence_date], unique: true, name: "index_driver_time_off_keeps_unique"
  end
end
