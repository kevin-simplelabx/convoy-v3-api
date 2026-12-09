class ClientInvoiceBlueprint < ApplicationBlueprint
  fields :kind, :number, :status, :client_id, :client_site_id, :invoice_id, :trip_id, :booking_id, :booking_cancellation_id, :bill_to_name, :issued_on, :due_on,
         :period_from, :period_to, :period_label, :subtotal, :gst, :total

  field(:display_status) { |i| i.display_status }
  field(:client_name) { |i| i.client.name }
  field(:balance) { |i| i.invoice? && i.issued? ? i.balance : nil }
  field(:invoice_number) { |i| i.invoice&.number } # a credit note's invoice ("For INV-…")

  view :detail do
    fields :bill_to_uen, :bill_to_address, :attention, :po, :terms_days, :gst_on, :gst_rate, :gst_mode, :notes, :reason,
           :issued_at, :voided_at, :created_at
    # The booking it was made for (V3 F2: pay before the trip, Invoice Booking).
    field(:booking_number) { |i| i.booking&.number }
    field(:paid) { |i| i.paid }
    field(:credited) { |i| i.credited }
    # A credit note: what of it was applied to another invoice as a payment (cancellation fee invoice, V3 F3).
    field(:credit_applied) { |i| i.credit_note? ? i.credit_applied : nil }
    # Manual invoicing (V3 F3): the draft's button reads Add to Invoice Log; the Invoice Log item of a record waiting there.
    field(:issue_label) { |_i, o| o[:manual] ? "Add to Invoice Log" : "Issue Invoice" }
    field(:log_item) { |i| i.log_item && { id: i.log_item.id, status: i.log_item.status, reference: i.log_item.reference } }
    field(:lines) do |i|
      i.lines.map do |l|
        { id: l.id, source: l.source, trip_id: l.trip_id, ref: l.ref, description: l.description, details: l.details,
          period_text: l.period_text, quantity: l.quantity, unit_price: l.unit_price, amount: l.amount,
          amount_overridden: l.amount_overridden, runs_amount: (l.runs_amount unless l.from_manual?),
          runs: l.runs.map { |r| { id: r.id, occurrence_id: r.occurrence_id, date: r.occurrence_date, start_time: Clock.hm(r.start_time), trip_label: r.trip_label, amount: r.amount, waived: r.waived,
                       cancelled_hours_before: r.cancelled_hours_before, booking_cancellation_item_id: r.booking_cancellation_item_id,
                       booking_trip_id: r.booking_trip_id, fee_text: r.fee_text,
                       waive_reason: r.waive_reason, waived_by: r.waived_by&.shown_name, waived_at: r.waived_at } } }
      end
    end
    field(:payments) do |i|
      i.payments.map { |p| { id: p.id, paid_on: p.paid_on, amount: p.amount, method: p.method, reference: p.reference, credit_note_id: p.credit_note_id, by: p.recorded_by&.shown_name } }
    end
    field(:credit_notes) do |i|
      i.credit_notes.map { |c| { id: c.id, number: c.number, issued_on: c.issued_on, total: c.total, credit_applied: c.credit_applied, reason: c.reason, status: c.status } }
    end
    field(:sends) { |i| i.sends.map { |s| { at: s.created_at, to: s.to_emails, cc: s.cc_emails, by: s.sent_by&.shown_name } } }
  end
end
