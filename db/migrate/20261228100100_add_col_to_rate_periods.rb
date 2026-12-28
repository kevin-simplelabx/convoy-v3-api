# V9-B1: the colour number of a period, which it keeps when it moves in the priority order.
class AddColToRatePeriods < ActiveRecord::Migration[8.1]
  def change
    add_column :pay_rate_periods, :col, :integer, limit: 2, null: false, default: 0
    add_column :rate_card_periods, :col, :integer, limit: 2, null: false, default: 0
  end
end
