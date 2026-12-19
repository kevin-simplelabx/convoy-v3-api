# V5-C1: Plan > Goals and Costs > Shared Fixed Costs (office rent, ops staff, software): a company cost a month, split equally over
# the own buses that run trips on the board day. Order = `position`. A row with a name and no amount is kept (the user is typing) but
# counts for nothing.
class CreateFleetPlanSharedCosts < ActiveRecord::Migration[8.1]
  def change
    create_table :fleet_plan_shared_costs do |t|
      t.references :company, null: false, foreign_key: true
      t.references :fleet_plan_setting, null: false, foreign_key: true
      t.string :name, null: false
      t.decimal :amount, precision: 12, scale: 2, null: false, default: 0
      t.integer :position, null: false, default: 0
      t.timestamps
    end
    add_check_constraint :fleet_plan_shared_costs, "amount >= 0", name: "fleet_plan_shared_costs_amount"
  end
end
