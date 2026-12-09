# Accounting Steps of one cancellation (V3 F1; was "What to Enter in Xero"): what finance enters by hand in their
# accounting software (Xero stays manual, decision 2026-12-08). Prepaid: credit note for the full value, fee invoice
# (GST standard-rated), apply the credit note, refund the rest or the difference due. Billed after the trip: the fee is a
# line on the next invoice (Client Invoices adds it), with a credit note when a cancelled trip was already invoiced.
# V3 F3: `documents` = the credit note / fee invoice made for it (Bookings::CancellationDocuments): numbered by Convoy, or
# waiting in the Invoice Log (Manual invoicing, `log_items`); the note says which.
module Bookings
  class CancellationAccounting < ApplicationService
    def initialize(cancellation)
      @row = cancellation
    end

    def call
      gst = Cancellations::Gst.new(on: @row.gst_on, rate: Cancellations::Gst.current.rate, mode: Cancellations::Gst.current.mode)
      lines = @row.items.select { it.confirmed && it.final_fee.to_d.positive? }.map(&:fee_line)
      out = Cancellations.accounting_steps(value: @row.value, fee: @row.fee.to_d, paid: @row.paid_amount, gst:, who: @row.bill_to_name,
                                           lines:, invoiced: invoiced?)
      { cancellation_id: @row.id, title: "Accounting Steps | #{@row.booking.number}",
        sub: "#{@row.prepaid? ? "Prepaid #{Cancellations.money(@row.paid_amount)}" : 'Billed after the trip'} | " \
             "Cancellation fee #{Cancellations.money(@row.fee)}#{' incl. GST' if @row.gst_on}",
        steps: out[:steps].each_with_index.map { |t, i| { n: i + 1, text: t } }, billing: out[:billing].billing,
        fee_lines: lines, documents: documents, log_items: log_items, note: }
    end

    private

    def docs = @docs ||= @row.documents.includes(:payments).to_a

    # "Credit note CN-2026-000003: S$120.00" / "Fee invoice (in the Invoice Log): S$60.00, waiting in the Invoice Log"
    def documents
      docs.map do |d|
        word = d.credit_note? ? "Credit note" : "Fee invoice"
        { id: d.id, kind: d.credit_note? ? "credit_note" : "fee_invoice", number: d.number, total: d.total, status: d.status, in_log: d.todo?,
          paid: (d.paid if d.invoice?), text: "#{word} #{d.number || '(in the Invoice Log)'}: #{Cancellations.money(d.total)}#{', waiting in the Invoice Log' if d.todo?}" }
      end
    end

    def log_items
      @row.log_items.sort_by(&:id).map { |i| { id: i.id, kind: i.kind, kind_label: InvoiceLogItem::KINDS[i.kind], title: i.title, status: i.status, reference: i.reference } }
    end

    def note
      if @row.log_items.any?
        "Manual invoicing: these steps are in the Invoice Log for finance to do in your accounting software and tick off."
      elsif docs.any?
        "Convoy Invoices: Convoy made the credit note and the fee invoice below. The refund is paid outside Convoy; mark it on the booking once done. " \
          "Linking an accounting software comes later (Integrations)."
      else
        "Enter these in your accounting software by hand. Linking an accounting software comes later (Integrations)."
      end
    end

    # A cancelled trip's Scheduler run already on an invoice that is not void (Invoice Now before the trip).
    def invoiced?
      trip_ids = Trip.where(booking_trip_id: @row.items.map(&:booking_trip_id)).select(:id)
      ClientInvoiceLineRun.where(active: true, occurrence_id: TripOccurrence.where(trip_id: trip_ids).select(:id)).exists?
    end
  end
end
