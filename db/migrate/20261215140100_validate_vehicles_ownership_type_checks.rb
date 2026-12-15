class ValidateVehiclesOwnershipTypeChecks < ActiveRecord::Migration[8.1]
  def change
    validate_check_constraint :vehicles, name: "vehicles_ownership_type"
    validate_check_constraint :vehicles, name: "vehicles_rental_own_bus_only"
  end
end
