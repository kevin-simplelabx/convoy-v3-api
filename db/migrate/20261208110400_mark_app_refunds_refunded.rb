# Convoy App personal bookings are refunded at once (simulated) when cancelled; cancellations recorded before V3 F2 have
# no refunded_at, so their payment status would say Refund Due. Mark them refunded when they were cancelled.
# safety_assured: data fix on a small table (cancellations of self-paid bookings), not in production yet.
class MarkAppRefundsRefunded < ActiveRecord::Migration[8.1]
  def up
    safety_assured do
      execute <<~SQL.squish
        UPDATE booking_cancellations c SET refunded_at = COALESCE(c.cancelled_at, c.updated_at)
        FROM bookings b
        WHERE b.id = c.booking_id AND b.payer = 'self' AND c.kind = 'cancellation' AND c.refund_amount > 0 AND c.refunded_at IS NULL
      SQL
    end
  end

  def down; end
end
