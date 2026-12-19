# Validates the CHECKs added by LiveMapDeviceStatus.
class ValidateLiveMapDeviceStatus < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    %w[source device_status alarm_type].each { validate_check_constraint :vehicle_live_positions, name: "vehicle_live_positions_#{it}" }
    validate_check_constraint :driver_locations, name: "driver_locations_device_status"
  end
end
