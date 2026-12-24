# Invoice Log > Undo (V3 F3; prototype invlog.js ilUndo): a done item goes back on the list and Convoy's record of its
# invoice / credit note goes back to waiting (no number), unless a payment was already recorded on it. The credit applied
# to a cancellation fee invoice when it was ticked off is taken back; a refund item un-marks the booking's refund.
module InvoiceLog
  class Undo < ApplicationService
    def initialize(item:, user:)
      @item = item
      @user = user
    end

    def call
      InvoiceLogItem.transaction do
        @item.lock!
        raise Error.new("This item is still to do, so there is nothing to undo", code: "not_done") if @item.open?

        reopen_record! if @item.needs_number?
        unmark_refund! if @item.refund? && @item.booking_cancellation
        @item.update!(status: "open", done_by: nil, done_at: nil)
      end
      @item
    end

    private

    def reopen_record!
      inv = @item.client_invoice
      inv.lock!
      return unless inv.issued?
      raise Error.new("#{inv.number} has a payment recorded, so it cannot go back to the list. Remove the payment first", code: "has_payments") if inv.payments.received.exists?
      raise Error.new("#{inv.number} has a credit note, so it cannot go back to the list. Cancel the credit note first", code: "has_credit_notes") if inv.credit_notes.issued.exists?
      raise Error.new("#{inv.number} was applied to an invoice, so it cannot go back to the list. Remove the credit from the invoice it pays first", code: "credit_applied") if inv.credit_applied.positive?

      inv.payments.each do |p|
        p.credit_note.update!(credit_applied: [ p.credit_note.credit_applied - p.amount, 0 ].max)
        p.destroy!
      end
      inv.update!(status: "todo", number: nil, issued_at: nil, issued_by: nil, audit_comment: "Back on the Invoice Log")
    end

    def unmark_refund!
      c = @item.booking_cancellation
      c.with_lock { c.update!(refunded_at: nil, refunded_by: nil, refund_reference: nil) }
    end
  end
end
