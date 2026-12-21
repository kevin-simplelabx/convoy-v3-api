# Validates the CHECKs and the foreign key added by VehicleTypeOnEachBus.
class ValidateVehicleTypeOnEachBus < ActiveRecord::Migration[8.1]
  def change
    validate_check_constraint :vehicle_types, name: "vehicle_types_min_seats"
    validate_check_constraint :vehicle_types, name: "vehicle_types_body_seats"
    validate_foreign_key :vehicles, :vehicle_types
  end
end
