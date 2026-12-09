# The unique index kept its old name when booking_cancel_request_trips became booking_cancellation_items.
class RenameBookingCancellationItemsIndex < ActiveRecord::Migration[8.1]
  def change
    rename_index :booking_cancellation_items, "index_booking_cancel_request_trips_unique", "index_booking_cancellation_items_unique"
  end
end
