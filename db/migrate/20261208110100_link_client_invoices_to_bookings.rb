# Invoices made for a booking (V3 F2): pay before the trip (Issue Invoice, Invoice Extra Trips) and after the trip per
# booking (Invoice Booking). A booking trip billed before the trip is a "run" of its line (like a Scheduler run or a
# booking cancellation fee), billed once while active (void frees it).
class LinkClientInvoicesToBookings < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    add_column :client_invoices, :booking_id, :bigint
    add_column :client_invoice_line_runs, :booking_trip_id, :bigint
    add_index :client_invoices, :booking_id, algorithm: :concurrently
    add_index :client_invoice_line_runs, :booking_trip_id, unique: true, where: "active", name: "index_client_invoice_line_runs_trip_billed_once",
                                                           algorithm: :concurrently
    add_foreign_key :client_invoices, :bookings, validate: false
    add_foreign_key :client_invoice_line_runs, :booking_trips, validate: false
    # safety_assured: replacing a check constraint on a table not in production yet; added unvalidated, validated next.
    safety_assured do
      remove_check_constraint :client_invoice_line_runs, name: "client_invoice_line_runs_one_source"
      remove_check_constraint :client_invoice_lines, name: "client_invoice_lines_source"
    end
    add_check_constraint :client_invoice_line_runs,
                         "num_nonnulls(occurrence_id, booking_cancellation_item_id, booking_trip_id) = 1 AND (occurrence_id IS NULL) = (occurrence_date IS NULL)",
                         name: "client_invoice_line_runs_one_source", validate: false
    add_check_constraint :client_invoice_lines, "source IN ('trip', 'late_cancel', 'manual', 'booking_trip')", name: "client_invoice_lines_source", validate: false
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
