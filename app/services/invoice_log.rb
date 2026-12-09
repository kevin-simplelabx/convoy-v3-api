# Finance > Invoice Log (V3 F3; prototype logic/mixins/invlog.js ilItem / ilOpen, bkpay-os.js bpRec): what Manual invoicing
# queues for finance to make in their own accounting software. Items are added with the change that needs them (same
# transaction); Mark Done / Undo are InvoiceLog::MarkDone / InvoiceLog::Undo.
#   InvoiceLog.add!(kind:, title:, …)              -> InvoiceLogItem
#   InvoiceLog.add_invoice!(invoice, title:, user:) -> InvoiceLogItem for a todo record (kind from the record)
#   InvoiceLog.open_count                          -> Integer (Finance flyout: "Invoice Log (2)")
module InvoiceLog
  module_function

  def add!(kind:, title:, user: nil, sub: nil, lines: [], amount: nil, client: nil, booking: nil, invoice: nil, cancellation: nil)
    InvoiceLogItem.create!(kind:, title:, sub:, lines:, amount:, client: client || invoice&.client, booking: booking || invoice&.booking,
                           client_invoice: invoice, booking_cancellation: cancellation || invoice&.booking_cancellation,
                           created_by: (user if user.is_a?(User)))
  end

  def add_invoice!(invoice, title:, user: nil, sub: nil, lines: nil)
    add!(kind: kind_of(invoice), title:, sub:, lines: lines || lines_of(invoice), amount: invoice.total, invoice:, user:)
  end

  def kind_of(invoice)
    return "credit_note" if invoice.credit_note?

    invoice.booking_cancellation_id ? "fee_invoice" : "invoice"
  end

  # One text line per invoice line: "SD26000012 Ad Hoc / Charter, 20 Nov 2026 09:00 (Changi to Marina): S$300.00".
  def lines_of(invoice)
    return [ "#{invoice.reason}: #{Cancellations.money(invoice.total)}" ] if invoice.credit_note?

    invoice.lines.map do |l|
      extra = l.details.presence || l.period_text.presence
      "#{"#{l.ref} " if l.ref.present?}#{l.description}#{" (#{extra})" if extra}: #{Cancellations.money(l.amount)}"
    end
  end

  def open_count = InvoiceLogItem.open.count

  # Finance > Invoice Log is in the flyout with Manual invoicing, or while items are still open.
  def summary(settings: FinanceSetting.current)
    counts = InvoiceLogItem.group(:status).count
    { mode: settings.invoicing_mode, manual: settings.invoicing_manual?, open_count: counts["open"].to_i, done_count: counts["done"].to_i,
      shown: settings.invoicing_manual? || counts["open"].to_i.positive? }
  end
end
