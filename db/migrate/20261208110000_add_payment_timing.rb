# When They Pay (V3 F2): per Managed Client (Billing Details, beside Payment Terms) and the copy each new booking takes
# with the terms. month = after the trip, monthly; booking = after the trip, per booking; before = before the trip.
# Client null = the default for its kind (individual: before, others: month). Booking null = an older booking (uses the
# client's setting now).
class AddPaymentTiming < ActiveRecord::Migration[8.1]
  TIMINGS = "payment_timing IS NULL OR payment_timing IN ('month', 'booking', 'before')"

  def change
    add_column :clients, :payment_timing, :string
    add_column :bookings, :payment_timing, :string
    add_column :bookings, :payment_terms_days, :integer
    add_check_constraint :clients, TIMINGS, name: "clients_payment_timing", validate: false
    add_check_constraint :bookings, TIMINGS, name: "bookings_payment_timing", validate: false
  end
end
