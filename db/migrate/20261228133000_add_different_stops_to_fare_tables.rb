# V9-E4: how a 2-way rider with different morning and afternoon stops is charged: the higher 2-way fare (default, as until
# now a table had no rule), half of each 2-way fare added up, or two 1-way fares added up.
class AddDifferentStopsToFareTables < ActiveRecord::Migration[8.1]
  def change
    add_column :fare_tables, :different_stops, :string, null: false, default: "higher"
    # One row per school year with fares: checked at once.
    safety_assured { add_check_constraint :fare_tables, "different_stops IN ('higher', 'half_each', 'two_one_way')", name: "fare_tables_different_stops" }
  end
end
