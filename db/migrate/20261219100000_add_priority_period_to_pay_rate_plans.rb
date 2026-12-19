# V5-E2 (R4): one Takes Priority period per rate plan. pay_rate_plans.priority_period_id replaces the flag on each
# period; the first flagged period (by position) of a plan is kept. Index concurrently; FK validated next. Nothing is
# released yet, so the flag column is dropped here.
class AddPriorityPeriodToPayRatePlans < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    add_column :pay_rate_plans, :priority_period_id, :bigint
    add_index :pay_rate_plans, :priority_period_id, algorithm: :concurrently
    add_foreign_key :pay_rate_plans, :pay_rate_periods, column: :priority_period_id, on_delete: :nullify, validate: false

    safety_assured { execute <<~SQL.squish }
      UPDATE pay_rate_plans SET priority_period_id = first_flagged.id
      FROM (SELECT DISTINCT ON (pay_rate_plan_id) id, pay_rate_plan_id FROM pay_rate_periods
            WHERE takes_priority ORDER BY pay_rate_plan_id, position, id) first_flagged
      WHERE pay_rate_plans.id = first_flagged.pay_rate_plan_id
    SQL

    safety_assured { remove_column :pay_rate_periods, :takes_priority } # moved to pay_rate_plans.priority_period_id above; no other reader
  end

  def down
    add_column :pay_rate_periods, :takes_priority, :boolean, default: false, null: false
    execute "UPDATE pay_rate_periods SET takes_priority = TRUE WHERE id IN (SELECT priority_period_id FROM pay_rate_plans WHERE priority_period_id IS NOT NULL)"
    remove_foreign_key :pay_rate_plans, column: :priority_period_id
    remove_index :pay_rate_plans, :priority_period_id, algorithm: :concurrently
    remove_column :pay_rate_plans, :priority_period_id
  end
end
