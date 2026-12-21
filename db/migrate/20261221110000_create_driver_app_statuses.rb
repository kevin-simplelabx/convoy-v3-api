# V6-B1 (note 2026-12-19-driver-report-shift-and-location, Q9b): the Driver app tells the office at once when shift, location
# permission, phone Location or GPS fix change, and every 2 minutes while On Shift. One row per driver account, overwritten (no
# history). `received_at` = the last message from the phone, which counts as "alive" next to a position (last signal of the
# driver and of the bus, V6-B2). The "still here" signal is gone: this status replaces it. Nothing is released yet.
class CreateDriverAppStatuses < ActiveRecord::Migration[8.1]
  def change
    create_table :driver_app_statuses do |t|
      t.references :driver_account, null: false, foreign_key: { on_delete: :cascade }, index: { unique: true }
      t.references :driver_phone, foreign_key: { on_delete: :nullify }
      t.boolean :shift, null: false
      t.string :loc, null: false, default: "ok"
      t.string :perm_location, null: false, default: "precise"
      t.boolean :perm_always, null: false, default: true
      t.boolean :perm_battery, null: false, default: true
      t.boolean :perm_notifications, null: false, default: true
      t.timestamptz :reported_at, null: false
      t.timestamptz :loc_since, null: false
      t.timestamptz :received_at, null: false
      t.timestamps
    end
    add_check_constraint :driver_app_statuses, "loc IN ('ok', 'perm', 'bg', 'svc', 'signal', 'saver')", name: "driver_app_statuses_loc"
    add_check_constraint :driver_app_statuses, "perm_location IN ('precise', 'approximate', 'off')", name: "driver_app_statuses_perm_location"

    safety_assured { remove_column :driver_locations, :still_here_at, :timestamptz, reason: "not released; the status message replaces Still here" }
  end
end
