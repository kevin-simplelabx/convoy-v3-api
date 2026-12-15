class ValidateTripsOperatorCostBasis < ActiveRecord::Migration[8.1]
  def change
    validate_check_constraint :trips, name: "trips_operator_cost_basis"
  end
end
