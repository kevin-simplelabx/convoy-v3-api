class ValidateFuelTypeOnVehicles < ActiveRecord::Migration[8.1]
  def change
    validate_check_constraint :vehicles, name: "vehicles_fuel_type"
  end
end
