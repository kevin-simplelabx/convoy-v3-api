# Booking payments (V3 F2, decided 08/12/2026; prototype logic/bkpay.js): when a client pays and the payment status of a
# booking, the same in Convoy OS, the Client Portal and the Convoy App. Pure rules here (no database); the facts come from
# BookingPayments::Loader (invoices, payments, credit notes, cancellations) and the views from BookingPayments::View.
# When They Pay (clients.payment_timing, always one of these three, copied onto each new booking with the Payment Terms):
#   month   = after the trip, monthly: the month's trips on the month-end invoice, due by the Payment Terms
#   booking = after the trip, per booking: one invoice once the booking's trips are done (Invoice Booking), due by the terms
#   before  = before the trip: invoiced once the booking is confirmed, due 7 days after the invoice and no later than 3 days
#             before the first trip; booked less than 3 days ahead = due at once
# The status is worked out from the booking's invoices and their payments (never set by hand); Draft and Void invoices do
# not count and credit notes reduce the balance. Refunds / amounts due after a cancellation come from the cancellation log.
module BookingPayments
  TIMINGS = { "month" => "After the trip, monthly", "booking" => "After the trip, per booking", "before" => "Before the trip" }.freeze
  DUE_AFTER_DAYS = 7
  DUE_BEFORE_TRIP_DAYS = 3

  # Issued invoices of a booking added up: numbers ("INV-7, INV-8"), total, paid, balance, the earliest due date still
  # open, how many.
  Invoices = Data.define(:numbers, :total, :paid, :balance, :due_on, :count) do
    def many? = count > 1
    def word = many? ? "Invoices" : "Invoice"
  end
  # One issued invoice: total, paid (payments), credited (credit notes not void), due date.
  Fact = Data.define(:id, :number, :total, :paid, :credited, :due_on) do
    def balance = [ total - paid - credited, 0.to_d ].max
  end
  # key, label, tone (neutral | info | warning | danger | success), sub (one line saying why).
  Status = Data.define(:key, :label, :tone, :sub)
  CxMoney = Data.define(:refund_due, :refunded, :balance_due)

  module_function

  def label(timing) = TIMINGS.fetch(timing, TIMINGS["month"])

  # A client's When They Pay (Billing Details, Managed Clients Payment card). pay_day / pay_day_text = the Usual Pay Day of a
  # monthly client (reference only: never a due date, a reminder or a status).
  def client_card(client)
    timing = client.payment_timing
    { timing:, timing_label: label(timing), terms_days: client.terms_days, text: text(timing, client.terms_days),
      pay_day: client.pay_day, pay_day_text: client.pay_day_text }
  end

  # "Usually pays on the 15th of the following month" / "…on the last day of the following month"; nil when no day.
  def pay_day_text(day)
    return nil if day.blank?

    "Usually pays on #{day.to_i >= 31 ? 'the last day' : "the #{day.to_i.ordinalize}"} of the following month"
  end

  # One line for the booking / Billing Details: "Before the trip: due 7 days after the invoice, no later than 3 days before
  # the first trip" or "After the trip, monthly, 30 days" / "…, due on receipt".
  def text(timing, terms_days)
    return "#{label(timing)}: due #{DUE_AFTER_DAYS} days after the invoice, no later than #{DUE_BEFORE_TRIP_DAYS} days before the first trip" if timing == "before"

    "#{label(timing)}, #{terms_days.to_i.positive? ? "#{terms_days} days" : 'due on receipt'}"
  end

  # Due date of a pay-before-the-trip invoice: 7 days after the invoice, no later than 3 days before the first trip;
  # booked less than 3 days ahead = the invoice date.
  def due_before(invoice_date, first_trip)
    a = invoice_date + DUE_AFTER_DAYS
    b = (first_trip || invoice_date) - DUE_BEFORE_TRIP_DAYS
    return invoice_date if b <= invoice_date

    [ a, b ].min
  end

  # The booking's issued invoices together, or nil when none.
  def aggregate(facts)
    return nil if facts.empty?

    open = facts.select { it.balance > 0.005 }.filter_map(&:due_on).min
    Invoices.new(numbers: facts.map(&:number).join(", "), total: facts.sum(0.to_d, &:total), paid: facts.sum(0.to_d, &:paid),
                 balance: facts.sum(0.to_d, &:balance), due_on: open, count: facts.size)
  end

  # Refunds and amounts due left from a booking's cancellations (done, prepaid; refunded / settled are marked in Convoy OS).
  # fee_invoiced: ids of cancellations whose fee is on an issued cancellation fee invoice (V3 F3): the amount due is then
  # on the invoices (user 2026-12-08), not counted again here.
  def cx_money(cancellations, fee_invoiced: Set.new)
    refund_due = refunded = balance_due = 0.to_d
    cancellations.each do |c|
      next unless c.done? && !c.paid_amount.nil?

      if c.refund_amount.positive?
        c.refunded_at ? refunded += c.refund_amount : refund_due += c.refund_amount
      end
      balance_due += c.due_amount if c.due_amount.positive? && !c.settled_at && !fee_invoiced.include?(c.id)
    end
    CxMoney.new(refund_due:, refunded:, balance_due:)
  end

  # The payment status. inv: Invoices or nil; card: paid | released (Convoy App personal bookings; "held" is never sent
  # while app payments are simulated and charged at once, user 2026-12-08); todo: an invoice waits in the Invoice Log (F3).
  def status(timing:, inv:, today:, cx: CxMoney.new(refund_due: 0, refunded: 0, balance_due: 0), all_cancelled: false, card: nil, todo: false)
    m = ->(x) { Cancellations.money(x) }
    d = ->(x) { Company.date_text(x.to_date) }
    return Status.new("held", "Card Held", "warning", "Charged when the buses are confirmed") if card == "held"
    return Status.new("released", "Released", "neutral", "Card hold released or PayNow refunded") if card == "released"
    return Status.new("refund_due", "Refund Due", "warning", "#{m.(cx.refund_due)} to refund after the cancellation") if cx.refund_due.positive?
    return Status.new("balance_due", "Balance Due", "danger", "#{m.(cx.balance_due)} still to pay after the cancellation") if cx.balance_due.positive?
    return Status.new("refunded", "Refunded", "neutral", "#{m.(cx.refunded)} refunded") if cx.refunded.positive? && all_cancelled
    return Status.new("paid", "Paid", "success", "") if card == "paid"

    return Status.new("not_invoiced", "Not Invoiced Yet", "neutral", "Pick the client first") unless timing # public request

    waiting = "In the Invoice Log for finance to make"
    if timing == "before"
      return Status.new("not_invoiced", "Not Invoiced Yet", "neutral", todo ? waiting : "Invoiced when the booking is confirmed") unless inv
      return Status.new("paid", "Paid", "success", "#{inv.word} #{inv.numbers}") if inv.balance <= 0.005
      return Status.new("part", "Partly Paid", "warning", "#{m.(inv.balance)} left on invoice #{inv.numbers}#{", due #{d.(inv.due_on)}" if inv.due_on}") if inv.paid.positive?
      return Status.new("overdue", "Overdue", "danger", "#{inv.word} #{inv.numbers} was due #{d.(inv.due_on)}") if inv.due_on && inv.due_on < today
      return Status.new("due_now", "Due Now", "danger", "#{inv.word} #{inv.numbers} #{m.(inv.balance)}") if inv.due_on && inv.due_on <= today

      return Status.new("awaiting", "Awaiting Payment", "info", "#{inv.word} #{inv.numbers} #{m.(inv.balance)}#{", due #{d.(inv.due_on)}" if inv.due_on}")
    end
    unless inv
      return Status.new("after", "Billed After Trip", "neutral", todo ? waiting : (timing == "booking" ? "Invoiced once the trips are done" : "On the month-end invoice"))
    end

    st = if inv.balance <= 0.005 then "Paid"
    elsif inv.due_on && inv.due_on < today then "Overdue"
    elsif inv.paid.positive? then "Partly Paid"
    else "Issued"
    end
    Status.new("invoiced", "Invoiced", { "Paid" => "success", "Overdue" => "danger" }.fetch(st, "info"), "#{inv.word} #{inv.numbers}: #{st}")
  end

  # Payment group of a status (Bookings Payment filter; prototype bpGrp): open (money owed either way), paid (settled),
  # od (overdue). BookingPayments::Groups does the same in SQL.
  Group = Data.define(:open, :od, :paid)
  def group(status)
    invoiced = status.key == "invoiced"
    open = %w[awaiting due_now overdue part refund_due balance_due].include?(status.key) || (invoiced && status.tone != "success")
    Group.new(open:, od: open && (%w[overdue balance_due].include?(status.key) || (invoiced && status.tone == "danger")),
              paid: %w[paid refunded].include?(status.key) || (invoiced && status.tone == "success"))
  end
end
