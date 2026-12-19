# Validates the foreign key added by AddPriorityPeriodToPayRatePlans.
class ValidatePriorityPeriodOnPayRatePlans < ActiveRecord::Migration[8.1]
  def change
    validate_foreign_key :pay_rate_plans, column: :priority_period_id
  end
end
