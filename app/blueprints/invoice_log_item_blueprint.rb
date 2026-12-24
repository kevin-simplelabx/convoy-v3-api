# Finance > Invoice Log item (V3 F3).
class InvoiceLogItemBlueprint < ApplicationBlueprint
  fields :kind, :status, :title, :sub, :lines, :amount, :reference, :note, :done_at, :created_at

  field(:kind_label) { |i| InvoiceLogItem::KINDS[i.kind] }
  field(:reference_label) { |i| i.reference_label }
  field(:needs_number) { |i| i.needs_number? }
  field(:client) { |i| i.client && { id: i.client.id, name: i.client.name } }
  field(:booking) { |i| i.booking && { id: i.booking.id, number: i.booking.number } }
  field(:booking_cancellation_id)
  field(:client_invoice) { |i| i.client_invoice && { id: i.client_invoice.id, kind: i.client_invoice.kind, number: i.client_invoice.number, status: i.client_invoice.status } }
  field(:created_by) { |i| i.created_by&.shown_name }
  field(:done_by) { |i| i.done_by&.shown_name }
  # "Done by Mei Ling on 9 Dec 2026 | INV-0042 | Sent by email"
  field(:done_text) do |i|
    next nil unless i.done?

    [ "Done by #{i.done_by&.shown_name || 'Convoy'} on #{Company.date_text(i.done_at.in_time_zone.to_date)}", i.reference, i.note ].compact_blank.join(" | ")
  end
  # The Mark Done dialog's hint for an item that stands for an invoice record.
  field(:hint) do |i|
    next nil unless i.needs_number?

    "The number goes on Convoy's record of this #{i.credit_note? ? 'credit note' : 'invoice'}, so bookings and the Client Portal show it with its payment status."
  end
end
