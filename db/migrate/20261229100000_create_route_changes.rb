# V9-R3: what changed for the people on a trip (or School Bus route), from when, and who is told when. New tables only.
class CreateRouteChanges < ActiveRecord::Migration[8.1]
  def change
    create_table :route_changes do |t|
      t.references :company, null: false, foreign_key: true, index: false
      t.string :source, null: false
      t.references :trip, foreign_key: { on_delete: :cascade }, index: false
      t.references :school_route, foreign_key: { on_delete: :cascade }, index: false
      t.references :bus_request, foreign_key: { on_delete: :nullify }
      t.date :from_on, null: false
      t.boolean :one_day, null: false, default: false
      # The trip as it was before the first edit; for the others, as they were last told (null = the same).
      t.jsonb :base, null: false
      t.jsonb :others_base
      t.datetime :tell_driver_at
      t.datetime :driver_sent_at
      t.integer :drivers_told, null: false, default: 0
      t.datetime :reminded_at
      t.string :others
      t.integer :families, null: false, default: 0
      t.string :others_mode, null: false, default: "none"
      t.datetime :tell_others_at
      t.datetime :others_sent_at
      t.integer :others_told, null: false, default: 0
      t.references :created_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.timestamps

      t.index %i[company_id from_on]
      t.index %i[trip_id from_on], where: "trip_id IS NOT NULL"
      t.index %i[school_route_id from_on], where: "school_route_id IS NOT NULL"
      # The job's three questions.
      t.index :tell_driver_at, where: "driver_sent_at IS NULL AND tell_driver_at IS NOT NULL", name: "index_route_changes_driver_waiting"
      t.index :tell_others_at, where: "others_sent_at IS NULL AND tell_others_at IS NOT NULL", name: "index_route_changes_others_waiting"
      t.index :from_on, where: "reminded_at IS NULL AND driver_sent_at IS NOT NULL", name: "index_route_changes_to_remind"
      t.check_constraint "num_nonnulls(trip_id, school_route_id) = 1", name: "route_changes_one_route"
      t.check_constraint "source IN ('trip_edit', 'bus_request', 'plan')", name: "route_changes_source"
      t.check_constraint "others IN ('parents', 'riders')", name: "route_changes_others"
      t.check_constraint "others_mode IN ('now', 'at', 'none')", name: "route_changes_others_mode"
      t.check_constraint "(others_mode = 'none') = (tell_others_at IS NULL)", name: "route_changes_others_time"
    end

    create_table :route_change_items do |t|
      t.references :company, null: false, foreign_key: true, index: false
      t.references :route_change, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.integer :position, null: false
      t.string :kind, null: false
      t.jsonb :params, null: false, default: {}

      t.index %i[route_change_id position], unique: true
    end

    # The changed trip as one driver has it: their first run with the change, and whether they know (Got It, Mark as Told).
    create_table :route_change_trips do |t|
      t.references :company, null: false, foreign_key: true, index: false
      t.references :route_change, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :driver, foreign_key: { on_delete: :cascade }
      t.references :operator_driver, foreign_key: { on_delete: :cascade }
      t.bigint :occurrence_id, null: false
      t.date :occurrence_date, null: false
      t.datetime :sent_at
      t.datetime :seen_at
      t.datetime :told_at
      t.references :told_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.timestamps

      t.index %i[route_change_id driver_id operator_driver_id], unique: true, nulls_not_distinct: true, name: "index_route_change_trips_on_change_and_driver"
      t.index %i[occurrence_id occurrence_date]
      t.check_constraint "num_nonnulls(driver_id, operator_driver_id) = 1", name: "route_change_trips_one_driver"
    end
  end
end
