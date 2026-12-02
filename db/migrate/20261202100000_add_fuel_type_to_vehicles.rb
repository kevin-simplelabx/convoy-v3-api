# What a bus runs on (Edit Vehicle; the Driver app's My Vehicle Today, Driver API-ISSUES #39). Null = not entered.
class AddFuelTypeToVehicles < ActiveRecord::Migration[8.1]
  def change
    add_column :vehicles, :fuel_type, :string
    add_check_constraint :vehicles, "fuel_type IN ('diesel', 'petrol', 'electric', 'hybrid')", name: "vehicles_fuel_type", validate: false
  end
end
