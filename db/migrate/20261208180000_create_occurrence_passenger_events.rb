# V3 I3 (gap 1.5): the history of a child's marks on a run (what, when, where, how, by whom), next to the current state in
# occurrence_passengers; plus the second contact's name on a School Run route list.
class CreateOccurrencePassengerEvents < ActiveRecord::Migration[8.1]
  def change
    create_table :occurrence_passenger_events do |t|
      t.references :company, null: false, foreign_key: true
      t.bigint :occurrence_id, null: false
      t.date :occurrence_date, null: false
      t.string :passenger_key, null: false
      t.string :kind, null: false
      t.datetime :at, null: false
      t.integer :position
      t.string :how
      t.string :by_name
      t.string :by_role, null: false, default: "driver"
      t.timestamps
    end
    add_index :occurrence_passenger_events, %i[occurrence_id occurrence_date at], name: "index_occurrence_passenger_events_on_run"

    add_column :trip_stop_students, :phone2_name, :string
    add_column :route_list_version_students, :phone2_name, :string
  end
end
