# On Shift / Off Shift in the Driver app (V2 prototype 24/11/2026, task B1): one flag per driver (not per company), its
# history, and the driver's latest on-shift position when no trip is running (R16: latest only, no history). Convoy OS
# does not show shift (Q3).
class CreateDriverShifts < ActiveRecord::Migration[8.1]
  def change
    # New drivers are on shift until they switch off (the prototype: no value = on).
    add_column :driver_accounts, :on_shift, :boolean, default: true, null: false
    add_column :driver_accounts, :shift_changed_at, :timestamptz

    create_table :driver_shift_events do |t|
      t.references :driver_account, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.boolean :on_shift, null: false
      t.timestamptz :at, null: false
      t.string :source, null: false
      t.timestamps
      t.index %i[driver_account_id at]
    end

    create_table :driver_locations do |t|
      t.references :driver_account, null: false, foreign_key: { on_delete: :cascade }, index: { unique: true }
      t.float :lat, null: false
      t.float :lng, null: false
      t.string :gps_signal
      t.timestamptz :recorded_at, null: false
      t.timestamptz :still_here_at
      t.timestamps
    end
  end
end
