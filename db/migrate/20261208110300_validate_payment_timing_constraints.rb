# Validates the constraints and foreign keys added unvalidated by the V3 F2 migrations.
class ValidatePaymentTimingConstraints < ActiveRecord::Migration[8.1]
  def change
    validate_check_constraint :clients, name: "clients_payment_timing"
    validate_check_constraint :bookings, name: "bookings_payment_timing"
    validate_check_constraint :client_invoice_line_runs, name: "client_invoice_line_runs_one_source"
    validate_check_constraint :client_invoice_lines, name: "client_invoice_lines_source"
    validate_foreign_key :client_invoices, :bookings
    validate_foreign_key :client_invoice_line_runs, :booking_trips
    validate_foreign_key :booking_cancellations, column: :refunded_by_id
    validate_foreign_key :booking_cancellations, column: :settled_by_id
  end
end
