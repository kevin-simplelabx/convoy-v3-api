# Invoice Log > Mark Done (V3 F3; prototype invlog.js ilDone): finance made the change in their accounting software. The
# number there goes on Convoy's record of the invoice / credit note (todo → issued with that number; Record Payment works
# as usual); a cancellation fee invoice is then paid from the cancellation's credit note. A refund item also marks the
# booking's refund as paid back (Mark Refunded). One tick at a time per item (row lock).
module InvoiceLog
  class MarkDone < ApplicationService
    def initialize(item:, user:, reference: nil, note: nil, at: Time.current)
      @item = item
      @user = user
      @reference = reference.to_s.squish.presence
      @note = note.to_s.strip.presence
      @at = at
    end

    def call
      InvoiceLogItem.transaction do
        @item.lock!
        raise Error.new("This item is already marked done. Reload the Invoice Log to see it", code: "already_done") if @item.done?
        raise Error.new("Enter the #{@item.reference_label.downcase.sub(' in your software', '')} you made in your software, then mark this done", field_code: "required", field: :reference) if @item.needs_number? && !@reference

        issue_record! if @item.needs_number?
        mark_refunded! if @item.refund? && @item.booking_cancellation
        @item.update!(status: "done", reference: @reference, note: @note, done_by: @user, done_at: @at)
      end
      @item
    rescue ActiveRecord::RecordNotUnique
      raise Error.new("#{@reference} is already used by another invoice or credit note. Enter the number your software gave this one", field_code: "exists", field: :reference)
    end

    private

    def issue_record!
      inv = @item.client_invoice
      inv.lock!
      return unless inv.todo?
      raise Error.new("#{@reference} is already used by another invoice or credit note. Enter the number your software gave this one", field_code: "exists", field: :reference) if ClientInvoice.where.not(id: inv.id).exists?(number: @reference)

      inv.update!(status: "issued", number: @reference, issued_on: @at.to_date, issued_at: @at, issued_by: @user, audit_comment: "Made in your software as #{@reference}")
      apply_credit!(inv) if inv.invoice? && inv.booking_cancellation_id
    end

    # A cancellation fee invoice is paid from the credit note made for the same cancellation (as Convoy Invoices does).
    def apply_credit!(inv)
      cn = ClientInvoice.where(booking_cancellation_id: inv.booking_cancellation_id, kind: "credit_note", status: %w[issued todo]).order(:id).first
      ClientInvoices::Money.new(invoice: inv, user: @user).apply_credit!(cn) if cn
    end

    def mark_refunded!
      c = @item.booking_cancellation
      c.with_lock { c.update!(refunded_at: @at, refunded_by: @user, refund_reference: @reference) unless c.refunded_at }
    end
  end
end
