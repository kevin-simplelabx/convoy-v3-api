# V4-F1: Plan (Trips > Plan, code name FleetPlan) settings and the places a bus is parked.
#   fleet_plan_settings (1 / company): revenue targets and the stretch %; fleet_plan_fixed_lines (7 / company): the standard fixed
#   cost per size and whether a line takes the standard or the bus's own records; fleet_plan_rates (3 / company): energy and
#   maintenance per km by energy type and size; fleet_plan_vehicle_goals: a bus's own target / stretch % / fixed total / order.
#   driver_parkings, vehicle_depots: where the bus is kept, history by `starts_on` (the same date replaces the entry).
#   companies.depot_lat / depot_lng: the pin of `depot_address` (one company depot).
class CreateFleetPlan < ActiveRecord::Migration[8.1]
  def change
    create_table :fleet_plan_settings do |t|
      t.references :company, null: false, foreign_key: true, index: { unique: true }
      t.decimal :target_small, precision: 12, scale: 2, null: false, default: 7500
      t.decimal :target_big, precision: 12, scale: 2, null: false, default: 10_000
      t.decimal :stretch_pct, precision: 5, scale: 2, null: false, default: 20
      t.timestamps
    end
    add_check_constraint :fleet_plan_settings, "target_small >= 0 AND target_big >= 0 AND stretch_pct >= 0", name: "fleet_plan_settings_amounts"

    create_table :fleet_plan_fixed_lines do |t|
      t.references :company, null: false, foreign_key: true
      t.references :fleet_plan_setting, null: false, foreign_key: true, index: false
      t.string :line, null: false
      t.decimal :small_amount, precision: 12, scale: 2, null: false, default: 0
      t.decimal :big_amount, precision: 12, scale: 2, null: false, default: 0
      t.string :source, null: false, default: "standard"
      t.timestamps
    end
    add_index :fleet_plan_fixed_lines, %i[fleet_plan_setting_id line], unique: true
    add_check_constraint :fleet_plan_fixed_lines, "line IN ('instalment', 'insurance', 'road_tax', 'parking', 'inspection', 'gps', 'washing')", name: "fleet_plan_fixed_lines_line"
    add_check_constraint :fleet_plan_fixed_lines, "source IN ('standard', 'records')", name: "fleet_plan_fixed_lines_source"
    add_check_constraint :fleet_plan_fixed_lines, "source = 'standard' OR line NOT IN ('inspection', 'gps')", name: "fleet_plan_fixed_lines_records_lines"
    add_check_constraint :fleet_plan_fixed_lines, "small_amount >= 0 AND big_amount >= 0", name: "fleet_plan_fixed_lines_amounts"

    create_table :fleet_plan_rates do |t|
      t.references :company, null: false, foreign_key: true
      t.references :fleet_plan_setting, null: false, foreign_key: true, index: false
      t.string :energy, null: false
      t.decimal :small_energy, precision: 8, scale: 4, null: false
      t.decimal :small_maintenance, precision: 8, scale: 4, null: false
      t.decimal :big_energy, precision: 8, scale: 4, null: false
      t.decimal :big_maintenance, precision: 8, scale: 4, null: false
      t.timestamps
    end
    add_index :fleet_plan_rates, %i[fleet_plan_setting_id energy], unique: true
    add_check_constraint :fleet_plan_rates, "energy IN ('diesel', 'hybrid', 'electric')", name: "fleet_plan_rates_energy"
    add_check_constraint :fleet_plan_rates, "small_energy >= 0 AND small_maintenance >= 0 AND big_energy >= 0 AND big_maintenance >= 0", name: "fleet_plan_rates_amounts"

    create_table :fleet_plan_vehicle_goals do |t|
      t.references :company, null: false, foreign_key: true
      t.references :vehicle, null: false, foreign_key: true, index: { unique: true }
      t.decimal :target, precision: 12, scale: 2
      t.decimal :stretch_pct, precision: 5, scale: 2
      t.decimal :fixed_monthly, precision: 12, scale: 2
      t.integer :position
      t.timestamps
    end
    add_check_constraint :fleet_plan_vehicle_goals, "target >= 0 AND stretch_pct >= 0 AND fixed_monthly >= 0", name: "fleet_plan_vehicle_goals_amounts"

    create_table :driver_parkings do |t|
      t.references :company, null: false, foreign_key: true
      t.references :driver, null: false, foreign_key: true, index: false
      t.text :address, null: false
      t.decimal :lat, precision: 10, scale: 7
      t.decimal :lng, precision: 10, scale: 7
      t.date :starts_on, null: false
      t.references :created_by, foreign_key: { to_table: :users, on_delete: :nullify }, index: false
      t.timestamps
    end
    add_index :driver_parkings, %i[driver_id starts_on], unique: true
    add_check_constraint :driver_parkings, "(lat IS NULL) = (lng IS NULL)", name: "driver_parkings_pin"

    create_table :vehicle_depots do |t|
      t.references :company, null: false, foreign_key: true
      t.references :vehicle, null: false, foreign_key: true, index: false
      t.text :address, null: false
      t.decimal :lat, precision: 10, scale: 7
      t.decimal :lng, precision: 10, scale: 7
      t.date :starts_on, null: false
      t.references :created_by, foreign_key: { to_table: :users, on_delete: :nullify }, index: false
      t.timestamps
    end
    add_index :vehicle_depots, %i[vehicle_id starts_on], unique: true
    add_check_constraint :vehicle_depots, "(lat IS NULL) = (lng IS NULL)", name: "vehicle_depots_pin"

    add_column :companies, :depot_lat, :decimal, precision: 10, scale: 7
    add_column :companies, :depot_lng, :decimal, precision: 10, scale: 7
    add_check_constraint :companies, "(depot_lat IS NULL) = (depot_lng IS NULL)", name: "companies_depot_pin", validate: false
  end
end
