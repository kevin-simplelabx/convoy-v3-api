# V8-B2 public booking link: cancel / accept ask for the last 4 digits of the booker's mobile. 5 wrong answers in a row
# lock both for 1 hour (link_locked_until); a right answer resets the count. A cancellation asked on the link has source
# link ("on the booking link").
class AddBookingLinkLock < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    add_column :bookings, :link_failed_attempts, :integer, null: false, default: 0
    add_column :bookings, :link_locked_until, :timestamptz
    remove_check_constraint :booking_cancellations, name: "booking_cancellations_source"
    add_check_constraint :booking_cancellations, "source IN ('os', 'portal', 'app', 'link')", name: "booking_cancellations_source", validate: false
    validate_check_constraint :booking_cancellations, name: "booking_cancellations_source"
  end

  def down
    remove_check_constraint :booking_cancellations, name: "booking_cancellations_source"
    add_check_constraint :booking_cancellations, "source IN ('os', 'portal', 'app')", name: "booking_cancellations_source"
    remove_column :bookings, :link_locked_until
    remove_column :bookings, :link_failed_attempts
  end
end
