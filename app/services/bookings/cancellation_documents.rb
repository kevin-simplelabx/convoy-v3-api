# The invoicing a confirmed cancellation needs (V3 F3; prototype bkpay-os.js bpCxDocs, cancel-os.js cxDo), by How You
# Invoice (Finance Settings):
# - trips already invoiced (on an issued invoice, or one waiting in the Invoice Log) or a booking paid before the trip:
#   a credit note for the full value of the cancelled trips (against the invoice they are on), a cancellation fee invoice
#   (GST standard-rated; its lines carry the fee items, so Client Invoices never bills them again) paid from that credit
#   (payment method "Credit note"). The refund left stays on the booking (Refund Due, Mark Refunded). Convoy Invoices: made
#   and numbered now. Manual: records waiting in the Invoice Log + items (credit note, fee invoice, refund, fee still due);
#   the credit is applied when finance ticks the fee invoice off;
# - billed after the trip and not invoiced yet: nothing (the fee goes on the next invoice, Client Invoices);
# - paid in the Convoy App (payer self): nothing (never invoiced; the app refunds at once).
#   Bookings::CancellationDocuments.call(cancellation:, user:) -> [ClientInvoice]
module Bookings
  class CancellationDocuments < ApplicationService
    def initialize(cancellation:, user:, today: Date.current, settings: FinanceSetting.current)
      @row = cancellation
      @booking = cancellation.booking
      @user = user
      @today = today
      @settings = settings
    end

    def call
      return [] if @booking.paid_by_self? || !@row.done?

      @conf = @row.items.select(&:confirmed)
      return [] if @conf.empty?

      on = invoices_with_trips
      return [] if on.empty? && @row.paid_amount.nil?

      ClientInvoice.transaction do
        cn = credit_note!(on.max_by(&:id)) if on.any? && value.positive?
        fee = fee_invoice!(cn) if @row.fee.to_d.positive?
        Money.new(invoice: fee, user: @user).apply_credit!(cn) if fee && cn && fee.issued? && cn.issued?
        log_money! if manual?
        [ cn, fee ].compact
      end
    end

    private

    Money = ClientInvoices::Money

    def manual? = @settings.invoicing_manual?
    def value = @conf.sum(0.to_d, &:price)
    def m(x) = Cancellations.money(x)
    def number = @booking.number

    # Invoices (issued or waiting in the log) with a cancelled trip on them: billed before the trip (booking trip) or its
    # Scheduler runs (Invoice Now, month-end).
    def invoices_with_trips
      trip_ids = @conf.map(&:booking_trip_id)
      runs = ClientInvoiceLineRun.where(active: true)
                                 .where("booking_trip_id IN (:ids) OR occurrence_id IN (:occ)", ids: trip_ids,
                                                                                                occ: TripOccurrence.where(trip_id: Trip.where(booking_trip_id: trip_ids).select(:id)).select(:id))
      ClientInvoice.where(kind: "invoice", status: %w[issued todo], id: ClientInvoiceLine.where(id: runs.select(:client_invoice_line_id)).select(:client_invoice_id)).to_a
    end

    def credit_note!(against)
      cn = Money.credit_note!(against, amount: value, reason: "Cancelled trips on booking #{number} (full value)", user: @user, booking: @booking,
                                       booking_cancellation: @row)
      lines = @conf.map { "#{it.trip_date.strftime('%-d %b %Y')} #{Clock.hm(it.start_time)} | #{it.label}: #{m(it.price)}" }
      lines << "Against invoice #{against.number || '(in the Invoice Log, not made yet)'}"
      ClientInvoices::Issue.call(invoice: cn, user: @user, date: @today, settings: @settings, lines:, audit: "Issued for the cancellation on #{number}",
                                 title: "Credit note for the cancelled trips on booking #{number}")
    end

    def fee_invoice!(cn)
      gst = Cancellations::Gst.current
      site = @booking.client_site&.own_billing? ? @booking.client_site : nil
      fees = @conf.select { it.final_fee.to_d.positive? }
      inv = ClientInvoice.create!(company_id: @booking.company_id, client: @booking.client, client_site: site, booking: @booking, booking_cancellation: @row,
                                  created_by: (@user if @user.is_a?(User)), **ClientInvoices::Draft.bill_to(@booking.client, site),
                                  po: @booking.po_number.presence || @booking.client.default_po, period_from: @today, period_to: @today, terms_days: 0,
                                  gst_on: @settings.gst_on, gst_rate: @settings.gst_rate, gst_mode: @settings.gst_mode,
                                  notes: ("Paid from the credit note for the cancelled trips." if cn))
      line = inv.lines.create!(position: 1, source: "late_cancel", ref: number, quantity: fees.size, amount: 0, period_text: @today.strftime("%-d %b %Y"),
                               description: fees.map(&:fee_line).join("; ").presence || "Cancellation fee")
      fees.each do |i|
        line.runs.create!(booking_cancellation_item: i, start_time: i.start_time, trip_label: i.label, amount: Cancellations.excl(i.final_fee, gst), fee_text: i.tier_text)
      end
      inv.lines.reset
      inv.recalculate!
      lines = fees.map(&:fee_line)
      lines << "Apply the credit note to it: #{m([ @row.fee.to_d, value ].min)}" if cn
      ClientInvoices::Issue.call(invoice: inv, user: @user, date: @today, due_on: @today, settings: @settings, lines:,
                                 audit: "Issued for the cancellation on #{number}", title: "Cancellation fee invoice for booking #{number}")
    end

    # Manual: what is left of the credit to pay back, or the fee still to collect (prepaid bookings).
    def log_money!
      return if @row.paid_amount.nil?

      if @row.refund_amount.positive?
        InvoiceLog.add!(kind: "refund", title: "Refund #{m(@row.refund_amount)} to #{@row.bill_to_name} (booking #{number})", amount: @row.refund_amount,
                        lines: [ "What is left of the credit after the cancellation fee" ], client: @booking.client, booking: @booking, cancellation: @row, user: @user)
      end
      return unless @row.due_amount.positive?

      InvoiceLog.add!(kind: "other", title: "Collect #{m(@row.due_amount)} still due on the cancellation fee (booking #{number})", amount: @row.due_amount,
                      client: @booking.client, booking: @booking, cancellation: @row, user: @user)
    end
  end
end
