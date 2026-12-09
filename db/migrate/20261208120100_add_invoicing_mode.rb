# How You Invoice (V3 F3): Finance Settings mode; invoice records waiting in the Invoice Log (status todo, no number);
# the cancellation a credit note / fee invoice was made for; a credit note applied to another invoice as a payment
# (method "Credit note"), so the credit is counted once (credit_applied on the credit note).
class AddInvoicingMode < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    add_column :finance_settings, :invoicing_mode, :string, null: false, default: "convoy"
    add_check_constraint :finance_settings, "invoicing_mode IN ('convoy', 'manual')", name: "finance_settings_invoicing_mode", validate: false
    add_column :client_invoices, :booking_cancellation_id, :bigint
    add_column :client_invoices, :credit_applied, :decimal, precision: 12, scale: 2, null: false, default: 0
    add_column :client_invoice_payments, :credit_note_id, :bigint
    add_index :client_invoices, :booking_cancellation_id, algorithm: :concurrently
    add_index :client_invoice_payments, :credit_note_id, algorithm: :concurrently
    add_foreign_key :client_invoices, :booking_cancellations, validate: false
    add_foreign_key :client_invoice_payments, :client_invoices, column: :credit_note_id, validate: false
    # safety_assured: replacing a check constraint on a table not in production yet; added unvalidated, validated next.
    safety_assured { remove_check_constraint :client_invoices, name: "client_invoices_status" }
    add_check_constraint :client_invoices, "status IN ('draft', 'todo', 'issued', 'void')", name: "client_invoices_status", validate: false
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
