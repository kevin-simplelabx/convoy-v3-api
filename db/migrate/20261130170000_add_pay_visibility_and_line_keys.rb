# Driver app My Earnings (B4–B6): the company chooses what drivers see (Show Pay to Drivers: live, confirmed months only,
# off), and a confirmed month's lines keep which part of the pay they are (key) with the paid units and the rate when one
# rate paid them all, so the app can show "12 trips · trip value 12 × S$14.00" for a frozen month too.
class AddPayVisibilityAndLineKeys < ActiveRecord::Migration[8.1]
  KEYS = {
    "Basic Salary" => "base", "Fallback Basic Salary" => "base", "Monthly Pay" => "base", "Shift Salary" => "base",
    "School Route Pay" => "route_pay", "Trip Pay" => "trip_pay", "Disposal Pay" => "hour_pay",
    "Daily Volume Incentives" => "daily_volume", "Weekly Target Incentives" => "weekly_target",
    "Monthly Target Incentives" => "monthly_target", "After-Guarantee Boost" => "after_guarantee", "Guarantee Top-Up" => "top_up"
  }.freeze

  def up
    add_column :companies, :pay_visibility, :string, default: "live", null: false
    add_column :driver_pay_month_lines, :key, :string
    add_column :driver_pay_month_lines, :paid_units, :decimal, precision: 12, scale: 2
    add_column :driver_pay_month_lines, :unit_rate, :decimal, precision: 12, scale: 2

    # Lines confirmed before this change: the key from the engine's label (small snapshot table, written only by Confirm).
    safety_assured do
      KEYS.each { |label, key| execute "UPDATE driver_pay_month_lines SET key = '#{key}' WHERE label = '#{label}'" }
      execute "UPDATE driver_pay_month_lines SET key = 'bonus' WHERE label LIKE 'Bonus: %'"
    end
  end

  def down
    remove_column :driver_pay_month_lines, :unit_rate
    remove_column :driver_pay_month_lines, :paid_units
    remove_column :driver_pay_month_lines, :key
    remove_column :companies, :pay_visibility
  end
end
