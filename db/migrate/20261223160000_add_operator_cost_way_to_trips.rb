# V7-G3: what the Operator Budget covers on a two-way trip: one way or both ways. A shuttle's default is both ways.
class AddOperatorCostWayToTrips < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    add_column :trips, :operator_cost_way, :string, default: "one", null: false
    add_check_constraint :trips, "operator_cost_way IN ('one', 'both')", name: "trips_operator_cost_way", validate: false
    validate_check_constraint :trips, name: "trips_operator_cost_way"
    # Nothing is released and the table is small: one statement is fine.
    safety_assured { execute "UPDATE trips SET operator_cost_way = 'both' WHERE kind = 'corporate_shuttle'" }
  end

  def down
    remove_column :trips, :operator_cost_way
  end
end
