# Validates the constraints and foreign keys added unvalidated by AddInvoicingMode (V3 F3).
class ValidateInvoicingModeConstraints < ActiveRecord::Migration[8.1]
  def change
    validate_check_constraint :finance_settings, name: "finance_settings_invoicing_mode"
    validate_check_constraint :client_invoices, name: "client_invoices_status"
    validate_foreign_key :client_invoices, :booking_cancellations
    validate_foreign_key :client_invoice_payments, column: :credit_note_id
  end
end
