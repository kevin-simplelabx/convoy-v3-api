# V5-D2 (Q11, R3): Live Map device status ring. The status (moving / parked / idle / weak / alarm) is worked out when a
# position arrives and stored with it; only Offline (nothing for 10+ minutes) is worked out on read. Each bus's last report
# keeps its source (phone = Convoy Driver app, tracker = GPS tracker; a tracker wins over the phone), the phone's accuracy and
# its Approximate / mock-location flags, and a tracker's ignition (`acc`) and alarm. Drivers with no vehicle (driver_locations)
# get the same status fields. Small tables (one row per bus / driver), nothing released yet: plain backfill.
class LiveMapDeviceStatus < ActiveRecord::Migration[8.1]
  def up
    add_column :vehicle_live_positions, :source, :string, null: false, default: "phone"
    add_column :vehicle_live_positions, :device_status, :string, null: false, default: "parked"
    add_column :vehicle_live_positions, :accuracy_m, :float
    add_column :vehicle_live_positions, :approximate, :boolean, null: false, default: false
    add_column :vehicle_live_positions, :mock, :boolean, null: false, default: false
    add_column :vehicle_live_positions, :acc, :boolean
    add_column :vehicle_live_positions, :alarm_type, :string
    # One row per bus: a plain backfill of the last reports.
    safety_assured do
      execute <<~SQL.squish
        UPDATE vehicle_live_positions p SET source = 'tracker' FROM tracking_devices d WHERE d.id = p.tracking_device_id AND d.kind = 'gps_tracker'
      SQL
      execute <<~SQL.squish
        UPDATE vehicle_live_positions
        SET device_status = CASE WHEN speed_kmh >= 2 THEN 'moving' WHEN occurrence_id IS NOT NULL THEN 'idle' ELSE 'parked' END
      SQL
    end
    add_check_constraint :vehicle_live_positions, "source IN ('phone', 'tracker')", name: "vehicle_live_positions_source", validate: false
    add_check_constraint :vehicle_live_positions, "device_status IN ('moving', 'parked', 'idle', 'weak', 'alarm')",
                         name: "vehicle_live_positions_device_status", validate: false
    add_check_constraint :vehicle_live_positions, "alarm_type IN ('sos', 'overspeed', 'vibration', 'power_cut', 'other')",
                         name: "vehicle_live_positions_alarm_type", validate: false

    add_column :driver_locations, :device_status, :string, null: false, default: "parked"
    add_column :driver_locations, :speed_kmh, :float
    add_column :driver_locations, :heading, :integer
    add_column :driver_locations, :accuracy_m, :float
    add_column :driver_locations, :approximate, :boolean, null: false, default: false
    add_column :driver_locations, :mock, :boolean, null: false, default: false
    add_check_constraint :driver_locations, "device_status IN ('moving', 'parked', 'weak')", name: "driver_locations_device_status", validate: false
  end

  def down
    remove_check_constraint :driver_locations, name: "driver_locations_device_status"
    %i[device_status speed_kmh heading accuracy_m approximate mock].each { remove_column :driver_locations, it }
    %w[source device_status alarm_type].each { remove_check_constraint :vehicle_live_positions, name: "vehicle_live_positions_#{it}" }
    %i[source device_status accuracy_m approximate mock acc alarm_type].each { remove_column :vehicle_live_positions, it }
  end
end
