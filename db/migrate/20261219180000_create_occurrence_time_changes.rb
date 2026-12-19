# V5-A2: why a run's time was changed for one date (This Date Only), and the files that back it up (a school letter, a
# photo). One row per run while its shift_minutes is not 0: each further change on the date updates it (by / at = the
# latest), the note and files stay; Back to the usual time, Undo and an Every Run change that drops the shift delete it.
# The usual time ("from") is not stored: it is start_time - shift_minutes on the run, so a trip edit can't make it stale.
# No FK to the partitioned trip_occurrences (as occurrence_notes); the pair (occurrence_id, occurrence_date) is unique.
class CreateOccurrenceTimeChanges < ActiveRecord::Migration[8.1]
  def change
    create_table :occurrence_time_changes do |t|
      t.references :company, null: false, foreign_key: true
      t.bigint :occurrence_id, null: false
      t.date :occurrence_date, null: false
      t.text :note
      t.references :changed_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.datetime :changed_at, null: false
      t.integer :files_count, null: false, default: 0
      t.timestamps
    end
    add_index :occurrence_time_changes, %i[occurrence_id occurrence_date], unique: true, name: "index_occurrence_time_changes_on_occurrence"
    add_check_constraint :occurrence_time_changes, "char_length(note) <= 500", name: "occurrence_time_changes_note_length"

    create_table :occurrence_time_change_files do |t|
      t.references :company, null: false, foreign_key: true
      t.references :occurrence_time_change, null: false, foreign_key: { on_delete: :cascade }, index: { name: "index_occurrence_time_change_files_on_change_id" }
      t.string :file, null: false
      t.references :uploaded_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.timestamps
    end
  end
end
