# V8-B3: a booking added to a Convoy App account by its Booking ID (Bookings > Add a Booking). The booking then shows in the
# person's Personal list of its company (ConvoyApp::Bookings.visible): read, track, cancel, accept changes. One row per
# account and booking; both sides cascade (an account deleted, a booking removed).
class CreateAppBookingLinks < ActiveRecord::Migration[8.1]
  def change
    create_table :app_booking_links do |t|
      t.references :company, null: false, foreign_key: true, index: false
      t.references :app_account, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :booking, null: false, foreign_key: { on_delete: :cascade }
      t.timestamps
    end
    add_index :app_booking_links, %i[app_account_id booking_id], unique: true
    add_index :app_booking_links, %i[company_id app_account_id]
  end
end
