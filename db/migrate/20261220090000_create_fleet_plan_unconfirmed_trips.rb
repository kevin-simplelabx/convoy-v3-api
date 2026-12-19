# V5-C2 (Q9): Plan > Unconfirmed Trips. A trip being discussed with a client (a quote), typed in with what is known and placed on a
# bus (or Unassigned) to see how it would fit: company-wide, shown on Live and every draft (not on saved versions), counted in the
# bus's revenue, clashes and the shared-cost divisor. Never reaches the Scheduler, Apply, drivers or clients. From / to are text
# only (no pins: no km, gaps unknown). Convert to Trip deletes the row with the trip's create.
class CreateFleetPlanUnconfirmedTrips < ActiveRecord::Migration[8.1]
  def change
    create_table :fleet_plan_unconfirmed_trips do |t|
      t.references :company, null: false, foreign_key: true
      t.string :title
      t.string :client_name
      t.references :client, foreign_key: { on_delete: :nullify }
      t.string :kind, null: false, default: "corporate_shuttle"
      t.integer :start_time, null: false
      t.integer :end_time, null: false
      t.integer :days, array: true, null: false, default: []
      t.string :from_text
      t.string :to_text
      t.integer :seats, null: false, default: 0
      t.decimal :monthly_price, precision: 12, scale: 2, null: false, default: 0
      t.references :vehicle, foreign_key: { on_delete: :nullify }
      t.text :note
      t.references :created_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.integer :lock_version, null: false, default: 0
      t.timestamps
    end
    add_check_constraint :fleet_plan_unconfirmed_trips, "kind IN ('corporate_shuttle', 'school_run', 'ad_hoc', 'airport_transfer', 'disposal')",
                         name: "fleet_plan_unconfirmed_trips_kind"
    add_check_constraint :fleet_plan_unconfirmed_trips, "btrim(coalesce(title, '')) <> '' OR btrim(coalesce(client_name, '')) <> ''",
                         name: "fleet_plan_unconfirmed_trips_named"
    add_check_constraint :fleet_plan_unconfirmed_trips, "start_time >= 0 AND end_time > start_time AND end_time <= 1439",
                         name: "fleet_plan_unconfirmed_trips_times"
    add_check_constraint :fleet_plan_unconfirmed_trips, "days <@ ARRAY[0, 1, 2, 3, 4, 5, 6]", name: "fleet_plan_unconfirmed_trips_days"
    add_check_constraint :fleet_plan_unconfirmed_trips, "seats >= 0 AND monthly_price >= 0", name: "fleet_plan_unconfirmed_trips_amounts"
    add_check_constraint :fleet_plan_unconfirmed_trips, "char_length(note) <= 500", name: "fleet_plan_unconfirmed_trips_note_length"
  end
end
