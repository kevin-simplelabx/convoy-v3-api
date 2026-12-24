# What the screens show of a booking's payment (V3 F2; prototype bkpay-os.js bpDetVals). From a Loader result.
#   badge    — Convoy OS Bookings list: key, label, tone, sub
#   customer — Client Portal / Convoy App booking detail: the badge + When They Pay
#   os       — Convoy OS booking detail Payment section: the badge, When They Pay, the invoices, the actions
module BookingPayments
  module View
    module_function

    def badge(result) = result.status.to_h

    # Follow-up (V3 F4): the date to follow up again on (latest follow-up), due once it has come and the booking is not settled.
    # text: "Follow up today" / "Follow up since 05/12" (the list row), due_text: "Follow-up due today / since 5 Dec 2026" (detail).
    def follow_up(booking, result, today: Date.current)
      on = booking.follow_up_on
      due = !on.nil? && on <= today && BookingPayments.group(result.status).open
      { next_on: on, due:, text: (due ? (on == today ? "Follow up today" : "Follow up since #{on.strftime('%d/%m')}") : nil),
        due_text: (due ? (on == today ? "Follow-up due today" : "Follow-up due since #{Company.date_text(on)}") : nil) }
    end

    # Customers never see the Invoice Log: an invoice waiting there reads "Invoice being prepared".
    def customer(booking, result)
      shown = result.todo && %w[not_invoiced after].include?(result.status.key) ? badge(result).merge(sub: "Invoice being prepared") : badge(result)
      shown.merge(timing: result.timing, timing_label: result.timing && BookingPayments.label(result.timing),
                  timing_text: result.timing && BookingPayments.text(result.timing, booking.payment_terms_now), copied: booking.payment_copied?)
    end

    def os(booking, result, today: Date.current)
      inv = result.invoices
      issue = Bookings::Invoicing.can_issue?(booking)
      text = result.timing && BookingPayments.text(result.timing, booking.payment_terms_now)
      customer(booking, result).merge(
        sub: result.status.sub,
        timing_text: booking.payment_copied? || text.nil? ? text : "#{text} (client setting now; older booking)",
        terms_days: booking.payment_terms_now,
        invoices: result.facts.map { |f| { id: f.id, number: f.number, total: f.total, paid: f.paid, credited: f.credited, balance: f.balance, due_on: f.due_on } },
        invoice_text: inv && invoice_text(inv),
        # The invoice Record Payment / View Invoice opens: the latest with a balance, else the latest.
        invoice_id: (result.facts.reverse.find { it.balance > 0.005 } || result.facts.last)&.id,
        record_payment_open: !inv.nil? && inv.balance > 0.005,
        draft_invoice_id: booking.invoices.find { it.invoice? && it.draft? }&.id,
        can_issue_invoice: issue,
        issue_label: issue ? (Bookings::Invoicing.own_invoices(booking).any? ? "Invoice Extra Trips" : "Issue Invoice") : nil,
        trips_to_invoice: issue ? Bookings::Invoicing.left_trips(booking).size : 0,
        can_invoice_booking: Bookings::Invoicing.can_draft?(booking, today:),
        cancellation_money: cancellation_money(booking, result.fee_invoiced),
        in_invoice_log: result.todo,
        follow_up: follow_up(booking, result, today:),
        timeline: Timeline.call(booking, result, today:)
      )
    end

    # "Invoices INV-7, INV-8: S$300.00, paid S$100.00, S$200.00 to pay"
    def invoice_text(inv)
      m = ->(x) { Cancellations.money(x) }
      "#{inv.word} #{inv.numbers}: #{m.(inv.total)}#{", paid #{m.(inv.paid)}" if inv.paid.positive?}#{", #{m.(inv.balance)} to pay" if inv.balance > 0.005}"
    end

    # Prepaid cancellations with money to give back (Mark Refunded) or still to collect (Mark Received), open or marked.
    # A fee on an issued cancellation fee invoice is collected on that invoice (V3 F3), so it is not listed here.
    def cancellation_money(booking, fee_invoiced = Set.new)
      booking.cancellations.select { it.done? && !it.paid_amount.nil? }.flat_map do |c|
        day = c.cancelled_at || c.requested_at
        list = []
        if c.refund_amount.positive?
          list << { cancellation_id: c.id, kind: "refund", amount: c.refund_amount, cancelled_at: day, done: !c.refunded_at.nil?, action: c.refunded_at ? nil : "Mark Refunded",
                    text: "Refund #{Cancellations.money(c.refund_amount)} after the cancellation on #{Company.date_text(day.to_date)}",
                    marked_at: c.refunded_at, marked_by: c.refunded_by&.name, reference: c.refund_reference }
        end
        if c.due_amount.positive? && !fee_invoiced.include?(c.id)
          list << { cancellation_id: c.id, kind: "due", amount: c.due_amount, cancelled_at: day, done: !c.settled_at.nil?, action: c.settled_at ? nil : "Mark Received",
                    text: "#{Cancellations.money(c.due_amount)} still due after the cancellation on #{Company.date_text(day.to_date)}",
                    marked_at: c.settled_at, marked_by: c.settled_by&.name, reference: c.settled_reference }
        end
        list
      end
    end
  end
end
