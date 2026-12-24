# V7-R8c: a Public Booking Form request has no client until the office picks one (Edit Booking). Every other source
# still needs one.
class AllowPublicBookingsWithoutClient < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    change_column_null :bookings, :client_id, true
    add_check_constraint :bookings, "client_id IS NOT NULL OR source = 'public'", name: "bookings_client_or_public", validate: false
    validate_check_constraint :bookings, name: "bookings_client_or_public"
  end

  def down
    remove_check_constraint :bookings, name: "bookings_client_or_public"
    change_column_null :bookings, :client_id, false
  end
end
