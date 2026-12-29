# V9-R2 step 1 (1 of 4): a trip's operational and price fields, with its stops, timings, legs, vehicle slots and price
# table, move to dated `trip_revisions`; `trips` keeps identity and office fields. `trip_run_lines` / `trip_stop_lines`
# give a timing / stop one id over every revision: the id its first row had, so every id stored or sent today stays.
# Structure only here; the old columns stay on `trips` (ignored by the model) until the revisions have run in production.
class CreateTripRevisions < ActiveRecord::Migration[8.1]
  SHAPE_TABLES = %i[trip_stops trip_runs trip_legs trip_run_groups trip_vehicle_slots trip_vehicle_requirements trip_price_cells].freeze

  def change
    # The id is the id of the row the line was first made with (never drawn from a sequence).
    %i[trip_run_lines trip_stop_lines].each do |table|
      create_table table, id: false do |t|
        t.bigint :id, primary_key: true, null: false, default: nil
        t.references :company, null: false, foreign_key: true
        t.references :trip, null: false, foreign_key: { on_delete: :cascade }
        t.timestamps
      end
    end

    create_table :trip_revisions do |t|
      t.references :company, null: false, foreign_key: true
      t.references :trip, null: false, foreign_key: true, index: false
      t.references :created_by, foreign_key: { to_table: :users }, index: false
      # In force from this date until the day before the next one (no end column: two can never overlap).
      t.date :valid_from, null: false
      # This date only; the revision before it comes back the day after.
      t.boolean :one_day, null: false, default: false
      # Replaced on its own first day, after its first runs had started: it keeps those runs, no other date.
      t.datetime :superseded_at

      t.integer :start_time, null: false
      t.integer :end_time, null: false
      t.decimal :hours, precision: 5, scale: 2
      t.integer :days, null: false, default: [], array: true
      t.integer :pax, null: false, default: 0
      t.boolean :luggage_on, null: false, default: false
      %i[luggage_cabin luggage_medium luggage_large luggage_extra_large luggage_oversized].each { |c| t.integer c, null: false, default: 0 }
      t.integer :vehicles_count, null: false, default: 1
      t.text :notes
      t.string :airport_direction
      t.string :flight_number
      t.integer :flight_time
      t.string :flight_city
      t.string :terminal
      t.integer :wait_minutes, null: false, default: 0
      t.boolean :meet_and_greet, null: false, default: false
      t.string :signboard_name
      t.boolean :shuttle_return, null: false, default: false
      t.boolean :shuttle_separate_return, null: false, default: false
      t.string :direction
      t.boolean :stop_times_set, null: false, default: false
      t.string :end_source
      t.boolean :school_time_estimated, null: false, default: false
      t.string :route_list_name
      t.datetime :route_list_imported_at

      t.decimal :price, precision: 12, scale: 2, null: false, default: 0
      t.string :price_per, null: false, default: "route"
      t.string :price_set, null: false, default: "same"
      t.string :price_basis, null: false, default: "trip"
      t.string :price_by, null: false, default: "all"
      t.boolean :hourly_rate, null: false, default: false
      t.decimal :meet_and_greet_fee, precision: 12, scale: 2, null: false, default: 0
      t.decimal :trip_value, precision: 10, scale: 2, null: false, default: 1
      t.string :trip_value_mode, null: false, default: "trips"
      t.string :trip_value_rounding, null: false, default: "up"
      t.string :trip_value_per, null: false, default: "run"
      t.decimal :trip_value_return, precision: 10, scale: 2
      t.decimal :operator_cost, precision: 12, scale: 2
      t.string :operator_cost_basis, null: false, default: "run"
      t.string :operator_cost_way, null: false, default: "one"
      t.timestamps

      t.index :trip_id
      t.index %i[trip_id valid_from], unique: true, where: "NOT one_day AND superseded_at IS NULL", name: "trip_revisions_one_per_start"
      t.index %i[trip_id valid_from], unique: true, where: "one_day AND superseded_at IS NULL", name: "trip_revisions_one_per_day"
      t.check_constraint "operator_cost_basis IN ('run', 'day', 'month', 'hour', 'trip')", name: "trip_revisions_operator_cost_basis"
      t.check_constraint "operator_cost_way IN ('one', 'both')", name: "trip_revisions_operator_cost_way"
      t.check_constraint "end_source IN ('set', 'road', 'guess')", name: "trip_revisions_end_source"
    end

    SHAPE_TABLES.each { |table| add_column table, :trip_revision_id, :bigint }
    add_column :trip_stops, :line_id, :bigint
    add_column :trip_runs, :line_id, :bigint
    # Every partition gets it; null on School Bus runs.
    add_column :trip_occurrences, :trip_revision_id, :bigint

    # The model no longer writes them.
    change_column_null :trips, :start_time, true
    change_column_null :trips, :end_time, true
  end
end
