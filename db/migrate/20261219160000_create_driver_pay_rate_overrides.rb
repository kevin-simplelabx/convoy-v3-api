# V5-E1 (Q12, Q12b): HR > Drivers > Pay Rate Override replaces the driver's Vehicle Types card. Each job is paid by the type
# of its bus; an override pays a period `as` a type, or at `min` (at least) a type's rate, with a reason. Old
# `driver_vehicle_types` rows are copied in as `as` overrides marked `legacy` (no reason given), then the old table is
# dropped (nothing released yet). A confirmed month keeps which override set each run's rate.
class CreateDriverPayRateOverrides < ActiveRecord::Migration[8.1]
  def up
    create_table :driver_pay_rate_overrides do |t|
      t.references :company, null: false, foreign_key: true
      t.references :driver, null: false, foreign_key: true, index: false
      t.references :vehicle_type, null: false, foreign_key: true
      t.string :mode, null: false, default: "as"
      t.string :reason
      t.text :note
      t.boolean :legacy, null: false, default: false
      t.date :starts_on, null: false
      t.date :ends_on
      t.references :set_by, foreign_key: { to_table: :users }
      t.datetime :set_at
      t.timestamps
    end
    add_index :driver_pay_rate_overrides, %i[driver_id starts_on], unique: true
    add_check_constraint :driver_pay_rate_overrides, "mode IN ('as', 'min')", name: "driver_pay_rate_overrides_mode"
    add_check_constraint :driver_pay_rate_overrides, "reason IS NULL OR reason IN ('shop', 'swap', 'relief', 'grade', 'other')",
                         name: "driver_pay_rate_overrides_reason"
    add_check_constraint :driver_pay_rate_overrides, "legacy OR reason IS NOT NULL", name: "driver_pay_rate_overrides_reason_required"
    add_check_constraint :driver_pay_rate_overrides, "reason IS DISTINCT FROM 'other' OR btrim(coalesce(note, '')) <> ''",
                         name: "driver_pay_rate_overrides_other_note"
    add_check_constraint :driver_pay_rate_overrides, "ends_on IS NULL OR ends_on >= starts_on", name: "driver_pay_rate_overrides_dates"

    # Copy, then drop: a plain INSERT … SELECT into a new table, and nothing is released yet (WIP Q12).
    safety_assured do
      execute <<~SQL.squish
        INSERT INTO driver_pay_rate_overrides (company_id, driver_id, vehicle_type_id, mode, legacy, starts_on, ends_on, set_at, created_at, updated_at)
        SELECT company_id, driver_id, vehicle_type_id, 'as', TRUE, starts_on, ends_on, created_at, created_at, updated_at FROM driver_vehicle_types
      SQL
      drop_table :driver_vehicle_types
    end

    add_column :driver_pay_month_runs, :rate_from_kind, :string
    add_column :driver_pay_month_runs, :rate_from_type, :string
  end

  def down
    remove_column :driver_pay_month_runs, :rate_from_type
    remove_column :driver_pay_month_runs, :rate_from_kind
    create_table :driver_vehicle_types do |t|
      t.references :company, null: false, foreign_key: true
      t.references :driver, null: false, foreign_key: true, index: false
      t.references :vehicle_type, null: false, foreign_key: true
      t.date :starts_on, null: false
      t.date :ends_on
      t.timestamps
    end
    add_index :driver_vehicle_types, %i[driver_id starts_on], unique: true
    safety_assured do
      execute <<~SQL.squish
        INSERT INTO driver_vehicle_types (company_id, driver_id, vehicle_type_id, starts_on, ends_on, created_at, updated_at)
        SELECT company_id, driver_id, vehicle_type_id, starts_on, ends_on, created_at, updated_at FROM driver_pay_rate_overrides WHERE mode = 'as'
      SQL
    end
    drop_table :driver_pay_rate_overrides
  end
end
