# Mark Refunded / Mark Received on a prepaid cancellation (V3 F2): who, when and the reference.
class AddRefundMarksToBookingCancellations < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    # safety_assured: nullable columns only, no default, no rewrite.
    safety_assured do
      change_table :booking_cancellations, bulk: true do |t|
        t.datetime :refunded_at
        t.bigint :refunded_by_id
        t.string :refund_reference
        t.datetime :settled_at
        t.bigint :settled_by_id
        t.string :settled_reference
      end
    end
    add_index :booking_cancellations, :refunded_by_id, algorithm: :concurrently
    add_index :booking_cancellations, :settled_by_id, algorithm: :concurrently
    add_foreign_key :booking_cancellations, :users, column: :refunded_by_id, validate: false
    add_foreign_key :booking_cancellations, :users, column: :settled_by_id, validate: false
  end
end
