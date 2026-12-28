# V9-B1: the order of the periods replaced Takes Priority (rate plans) and Override (rate cards); no reader is left.
class DropPeriodPriorityFlags < ActiveRecord::Migration[8.1]
  def up
    safety_assured do
      remove_column :pay_rate_plans, :priority_period_id
      remove_column :rate_card_periods, :override
    end
  end

  # The flags come back empty: the first period in order wins, which gives the same rates.
  def down
    add_column :rate_card_periods, :override, :boolean, null: false, default: false
    add_reference :pay_rate_plans, :priority_period, foreign_key: { to_table: :pay_rate_periods, on_delete: :nullify }
  end
end
