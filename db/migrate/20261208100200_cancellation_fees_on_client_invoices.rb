# Client Invoices (V3 F1): a cancellation fee line bills a Scheduler run the client cancelled (fee by the client's policy)
# or a booking cancellation item (the fee confirmed then). Waive keeps the reason and who / when; Bill It undoes it.
# The late-cancellation cut-off (clients.late_cancel_hours) is replaced by the cancellation policy.
# safety_assured: not in production yet; the column is no longer read by this release.
class CancellationFeesOnClientInvoices < ActiveRecord::Migration[8.1]
  def up
    safety_assured do
      change_table :client_invoice_line_runs, bulk: true do |t|
        t.bigint :booking_cancellation_item_id
        t.string :fee_text
        t.text :waive_reason
        t.bigint :waived_by_id
        t.datetime :waived_at
      end
      change_column_null :client_invoice_line_runs, :occurrence_id, true
      change_column_null :client_invoice_line_runs, :occurrence_date, true
      add_foreign_key :client_invoice_line_runs, :booking_cancellation_items
      add_foreign_key :client_invoice_line_runs, :users, column: :waived_by_id
      add_check_constraint :client_invoice_line_runs, "num_nonnulls(occurrence_id, booking_cancellation_item_id) = 1 AND (occurrence_id IS NULL) = (occurrence_date IS NULL)",
                           name: "client_invoice_line_runs_one_source"
      add_index :client_invoice_line_runs, :booking_cancellation_item_id, unique: true, where: "active", name: "index_client_invoice_line_runs_fee_billed_once"
      add_index :client_invoice_line_runs, :waived_by_id
      remove_column :clients, :late_cancel_hours, :integer, default: 24, null: false
    end
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
