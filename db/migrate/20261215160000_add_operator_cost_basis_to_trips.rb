# V4-B4 (Q4): trips.operator_cost is now the Operator Budget, and operator_cost_basis says what it is per:
# run | day | month (Corporate Shuttle), hour (Disposal priced per hour), trip (every other trip). Only run, hour and
# trip budgets are copied onto runs as their operator cost (as before); day and month only pre-fill agreed pay.
class AddOperatorCostBasisToTrips < ActiveRecord::Migration[8.1]
  def up
    add_column :trips, :operator_cost_basis, :string, null: false, default: "run"
    add_check_constraint :trips, "operator_cost_basis IN ('run', 'day', 'month', 'hour', 'trip')", name: "trips_operator_cost_basis",
                                                                                                    validate: false
    # Data only: existing trips get the basis the trip form now shows (shuttles keep run, so nothing changes on runs).
    safety_assured do
      execute(<<~SQL.squish)
        UPDATE trips SET operator_cost_basis = CASE WHEN kind = 'disposal' AND hourly_rate THEN 'hour' ELSE 'trip' END
        WHERE kind <> 'corporate_shuttle'
      SQL
    end
  end

  def down
    remove_check_constraint :trips, name: "trips_operator_cost_basis"
    remove_column :trips, :operator_cost_basis
  end
end
