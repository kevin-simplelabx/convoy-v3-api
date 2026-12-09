# One cancellation log per booking (V3 F1): booking_cancel_requests becomes booking_cancellations, holding the customer's
# requests (open / accepted / declined) and the cancellations done (free, or confirmed with the final fee, waived or
# reduced), with what happens to the money. Its trips become items with the price, tier and fee of each trip.
# safety_assured: not in production yet; the renamed tables are read only through the models changed in this release.
class ReworkBookingCancellations < ActiveRecord::Migration[8.1]
  def up
    safety_assured do
      rename_table :booking_cancel_requests, :booking_cancellations
      rename_table :booking_cancel_request_trips, :booking_cancellation_items
      rename_column :booking_cancellation_items, :booking_cancel_request_id, :booking_cancellation_id
      rename_column :booking_cancellations, :fee_quoted, :policy_fee

      change_table :booking_cancellations, bulk: true do |t|
        t.string :kind, null: false, default: "request"
        t.string :source, null: false, default: "os"
        t.string :how
        t.bigint :request_id
        t.datetime :cancelled_at
        t.bigint :cancelled_by_id
        t.bigint :cancelled_by_client_user_id
        t.bigint :cancelled_by_app_account_id
        t.string :cancelled_by_name
        t.decimal :value, precision: 12, scale: 2, null: false, default: 0
        t.decimal :fee, precision: 12, scale: 2
        t.string :override_kind
        t.text :override_reason
        t.bigint :override_by_id
        t.datetime :override_at
        t.decimal :paid_amount, precision: 12, scale: 2
        t.string :billing
        t.decimal :refund_amount, precision: 12, scale: 2, null: false, default: 0
        t.decimal :due_amount, precision: 12, scale: 2, null: false, default: 0
        t.string :bill_to_name
        t.boolean :gst_on, null: false, default: false
      end
      add_foreign_key :booking_cancellations, :booking_cancellations, column: :request_id
      add_foreign_key :booking_cancellations, :users, column: :cancelled_by_id
      add_foreign_key :booking_cancellations, :client_users, column: :cancelled_by_client_user_id
      add_foreign_key :booking_cancellations, :app_accounts, column: :cancelled_by_app_account_id, on_delete: :nullify
      add_foreign_key :booking_cancellations, :users, column: :override_by_id
      add_index :booking_cancellations, :request_id
      add_index :booking_cancellations, :cancelled_by_id
      add_index :booking_cancellations, :cancelled_by_client_user_id
      add_index :booking_cancellations, :cancelled_by_app_account_id
      add_index :booking_cancellations, :override_by_id

      # Old requests came from the Convoy App (client user or app account) or were recorded in Convoy OS.
      execute <<~SQL.squish
        UPDATE booking_cancellations SET source = CASE WHEN requested_by_id IS NULL AND (requested_by_client_user_id IS NOT NULL OR requested_by_app_account_id IS NOT NULL) THEN 'app' ELSE 'os' END
      SQL
      execute "ALTER TABLE booking_cancellations DROP CONSTRAINT booking_cancel_requests_requested_by_one"
      execute "ALTER TABLE booking_cancellations DROP CONSTRAINT booking_cancel_requests_scope"
      execute "ALTER TABLE booking_cancellations DROP CONSTRAINT booking_cancel_requests_scope_target"
      add_check_constraint :booking_cancellations, "num_nonnulls(requested_by_id, requested_by_client_user_id, requested_by_app_account_id) <= 1", name: "booking_cancellations_requested_by_one"
      add_check_constraint :booking_cancellations, "num_nonnulls(cancelled_by_id, cancelled_by_client_user_id, cancelled_by_app_account_id) <= 1", name: "booking_cancellations_cancelled_by_one"
      add_check_constraint :booking_cancellations, "scope IN ('booking', 'day', 'trip')", name: "booking_cancellations_scope"
      add_check_constraint :booking_cancellations, "(scope = 'trip') = (booking_trip_id IS NOT NULL) AND (scope = 'day') = (booking_day_id IS NOT NULL)", name: "booking_cancellations_scope_target"
      add_check_constraint :booking_cancellations, "(kind = 'request' AND status IN ('open', 'accepted', 'declined')) OR (kind = 'cancellation' AND status = 'done')", name: "booking_cancellations_kind_status"
      add_check_constraint :booking_cancellations, "source IN ('os', 'portal', 'app')", name: "booking_cancellations_source"
      add_check_constraint :booking_cancellations, "override_kind IS NULL OR override_kind IN ('waive', 'reduce')", name: "booking_cancellations_override_kind"
      add_check_constraint :booking_cancellations, "billing IS NULL OR billing IN ('none', 'next_invoice', 'refund', 'refund_full', 'due')", name: "booking_cancellations_billing"
      add_check_constraint :booking_cancellations, "how IS NULL OR how IN ('phone', 'email', 'whatsapp', 'in_person')", name: "booking_cancellations_how"

      change_table :booking_cancellation_items, bulk: true do |t|
        t.date :trip_date
        t.integer :start_time
        t.string :label
        t.string :pickup
        t.string :dropoff
        t.decimal :price, precision: 12, scale: 2, null: false, default: 0
        t.decimal :policy_fee, precision: 12, scale: 2, null: false, default: 0
        t.string :tier_text
        t.boolean :confirmed, null: false, default: true
        t.decimal :final_fee, precision: 12, scale: 2
      end
      execute <<~SQL.squish
        UPDATE booking_cancellation_items i SET trip_date = d.date, start_time = t.start_time, price = t.estimate_amount, confirmed = TRUE
        FROM booking_trips t JOIN booking_days d ON d.id = t.booking_day_id WHERE t.id = i.booking_trip_id
      SQL
      change_column_null :booking_cancellation_items, :trip_date, false
      change_column_null :booking_cancellation_items, :start_time, false
      # Postpaid fees still to bill (Client Invoices reads them by trip date).
      add_index :booking_cancellation_items, :trip_date, where: "final_fee > 0", name: "index_booking_cancellation_items_fees"
    end
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
