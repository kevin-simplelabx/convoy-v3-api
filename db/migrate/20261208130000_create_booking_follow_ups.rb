# Booking payment follow-up (V3 F4, 08/12/2026): ops and finance log who chased the client for a booking's money. Rows are
# never edited or deleted. bookings.follow_up_on = the latest follow-up's "follow up again on" date (null = none), kept by
# BookingFollowUps::Create so the Bookings list and the bell filter in SQL.
class CreateBookingFollowUps < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    create_table :booking_follow_ups do |t|
      t.references :company, null: false, foreign_key: true, index: false
      t.references :booking, null: false, foreign_key: true, index: false
      t.string :how, null: false
      t.text :note, null: false
      t.date :next_on
      t.references :by, foreign_key: { to_table: :users }
      t.string :by_name
      t.timestamps
      t.check_constraint "how IN ('call', 'email', 'wa', 'meet')", name: "booking_follow_ups_how"
      t.index %i[booking_id created_at id], name: "index_booking_follow_ups_on_booking_order"
      t.index :company_id
    end

    add_column :bookings, :follow_up_on, :date
    add_index :bookings, %i[company_id follow_up_on], where: "follow_up_on IS NOT NULL", algorithm: :concurrently,
                                                     name: "index_bookings_on_company_id_and_follow_up_on"
  end
end
