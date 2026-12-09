# How You Invoice + Invoice Log (V3 F3, 08/12/2026). Finance Settings: Convoy Invoices (Convoy numbers and issues) or
# Manual (the company's own accounting software). Manual: each change finance must make there is one Invoice Log item
# (new invoice, credit note, cancellation fee invoice, refund, other), ticked off with the number from their software.
class CreateInvoiceLogItems < ActiveRecord::Migration[8.1]
  def change
    create_table :invoice_log_items do |t|
      t.references :company, null: false, foreign_key: true, index: false
      t.string :kind, null: false
      t.string :status, null: false, default: "open"
      t.string :title, null: false
      t.string :sub
      t.text :lines, array: true, null: false, default: []
      t.decimal :amount, precision: 12, scale: 2
      t.references :client, foreign_key: true
      t.references :booking, foreign_key: true
      t.references :client_invoice, foreign_key: true, index: false
      t.references :booking_cancellation, foreign_key: true
      t.string :reference
      t.text :note
      t.references :created_by, foreign_key: { to_table: :users }
      t.references :done_by, foreign_key: { to_table: :users }
      t.datetime :done_at
      t.timestamps
      t.check_constraint "kind IN ('invoice', 'credit_note', 'fee_invoice', 'refund', 'other')", name: "invoice_log_items_kind"
      t.check_constraint "status IN ('open', 'done')", name: "invoice_log_items_status"
      t.check_constraint "(status = 'done') = (done_at IS NOT NULL)", name: "invoice_log_items_done"
      t.index %i[company_id status created_at], name: "index_invoice_log_items_on_company_status"
      t.index :client_invoice_id, unique: true, where: "client_invoice_id IS NOT NULL"
    end
  end
end
