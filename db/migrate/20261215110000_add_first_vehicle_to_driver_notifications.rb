# V4-A3: vehicle_assigned lines say whether it is the driver's first default vehicle (worked out when the line is written).
class AddFirstVehicleToDriverNotifications < ActiveRecord::Migration[8.1]
  def change
    add_column :driver_notifications, :first_vehicle, :boolean, default: false, null: false
  end
end
