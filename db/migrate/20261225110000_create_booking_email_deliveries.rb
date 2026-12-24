# V8-R4: one row per booking email (E9, E10, E11 after Bus Details, E14, E15, E17 Bus Details), written by
# Bookings::Emails when it queues the mail and stamped when it is delivered (sent, or filtered by MailGuard on staging).
# E17 goes once per run (unique); E11 follows a bus / driver change only on a run that had its E17 (V8-B4). A run is
# pointed at by (occurrence_id, occurrence_date), with no FK (partitioned table, as every other pointer).
class CreateBookingEmailDeliveries < ActiveRecord::Migration[8.1]
  def change
    create_table :booking_email_deliveries do |t|
      t.references :company, null: false, foreign_key: true
      t.references :booking, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :booking_trip, foreign_key: { on_delete: :nullify }, index: { where: "booking_trip_id IS NOT NULL" }
      t.bigint :occurrence_id
      t.date :occurrence_date
      t.string :kind, null: false
      t.string :variant
      t.string :recipient_email, null: false
      t.string :status, null: false, default: "queued"
      t.timestamptz :sent_at
      t.string :message_id
      t.timestamps

      t.check_constraint "kind IN ('e9', 'e10', 'e11', 'e14', 'e15', 'e17')", name: "booking_email_deliveries_kind"
      t.check_constraint "status IN ('queued', 'sent', 'filtered')", name: "booking_email_deliveries_status"
      t.check_constraint "num_nonnulls(occurrence_id, occurrence_date) IN (0, 2)", name: "booking_email_deliveries_run"
    end
    add_index :booking_email_deliveries, %i[booking_id kind]
    add_index :booking_email_deliveries, %i[occurrence_id occurrence_date kind], where: "occurrence_id IS NOT NULL",
                                                                                  name: "index_booking_email_deliveries_on_run"
    add_index :booking_email_deliveries, %i[occurrence_id occurrence_date], unique: true, where: "kind = 'e17'",
                                                                             name: "index_booking_email_deliveries_bus_details_once"
  end
end
