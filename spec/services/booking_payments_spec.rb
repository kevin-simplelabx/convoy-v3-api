require "rails_helper"

# Port of the "Booking payments" tests in Convoy Project V3/logic/tests.js (logic/bkpay.js). invTot / invOf are not
# ported: invoice totals are kept on the row (ClientInvoice#recalculate!) and the Loader finds a booking's invoices.
RSpec.describe BookingPayments do
  let(:d) { ->(s) { Date.iso8601(s) } }

  it "works out due dates before the trip" do
    expect([ described_class.due_before(d.("2027-01-01"), d.("2027-01-30")), described_class.due_before(d.("2027-01-01"), d.("2027-01-06")),
             described_class.due_before(d.("2027-01-01"), d.("2027-01-03")) ])
      .to eq([ d.("2027-01-08"), d.("2027-01-03"), d.("2027-01-01") ])
  end

  it "words the Usual Pay Day (reference only)" do
    expect([ described_class.pay_day_text(nil), described_class.pay_day_text(1), described_class.pay_day_text(15), described_class.pay_day_text(22), described_class.pay_day_text(31) ])
      .to eq([ nil, "Usually pays on the 1st of the following month", "Usually pays on the 15th of the following month",
               "Usually pays on the 22nd of the following month", "Usually pays on the last day of the following month" ])
  end

  it "labels each status: before the trip, after the trip, cancellations and app cards" do
    inv = ->(paid, bal, due) { described_class::Invoices.new(numbers: "INV-1", total: 100.to_d, paid: paid.to_d, balance: bal.to_d, due_on: due && d.(due), count: 1) }
    cx = ->(refund_due: 0, refunded: 0, balance_due: 0) { described_class::CxMoney.new(refund_due: refund_due.to_d, refunded: refunded.to_d, balance_due: balance_due.to_d) }
    st = ->(timing: "before", inv: nil, **o) { described_class.status(timing:, inv:, today: d.("2027-01-10"), **o).label }

    expect([ st.(inv: nil), st.(inv: inv.(0, 100, "2027-01-15")), st.(inv: inv.(0, 100, "2027-01-10")), st.(inv: inv.(0, 100, "2027-01-05")),
             st.(inv: inv.(40, 60, "2027-01-15")), st.(inv: inv.(100, 0, "2027-01-15")), st.(timing: "month"), st.(timing: "booking", inv: inv.(0, 100, "2027-02-01")),
             st.(cx: cx.(refund_due: 50), inv: inv.(100, 0, nil)), st.(cx: cx.(balance_due: 20)), st.(cx: cx.(refunded: 100), all_cancelled: true),
             st.(card: "held"), st.(card: "released") ])
      .to eq([ "Not Invoiced Yet", "Awaiting Payment", "Due Now", "Overdue", "Partly Paid", "Paid", "Billed After Trip", "Invoiced", "Refund Due",
               "Balance Due", "Refunded", "Card Held", "Released" ])
  end

  it "adds up a booking with two invoices (extra trips) and says when one waits in the Invoice Log" do
    facts = [ described_class::Fact.new(id: 1, number: "INV-1", total: 100.to_d, paid: 100.to_d, credited: 0.to_d, due_on: d.("2027-01-05")),
              described_class::Fact.new(id: 2, number: "INV-2", total: 40.to_d, paid: 0.to_d, credited: 0.to_d, due_on: d.("2027-01-09")) ]
    ag = described_class.aggregate(facts)
    expect([ ag.numbers, ag.total, ag.balance, ag.due_on, ag.count,
             described_class.status(timing: "before", today: d.("2027-01-01"), inv: ag).label,
             described_class.status(timing: "before", today: d.("2027-01-01"), inv: nil, todo: true).sub ])
      .to eq([ "INV-1, INV-2", 140, 40, d.("2027-01-09"), 2, "Partly Paid", "In the Invoice Log for finance to make" ])
  end

  it "takes credit notes off the balance and says why in one line" do
    fact = described_class::Fact.new(id: 1, number: "INV-2027-000004", total: 218.to_d, paid: 0.to_d, credited: 18.to_d, due_on: d.("2027-01-12"))
    ag = described_class.aggregate([ fact ])
    s = described_class.status(timing: "before", today: d.("2027-01-10"), inv: ag)
    expect([ ag.balance, s.key, s.tone, s.sub ]).to eq([ 200, "awaiting", "info", "Invoice INV-2027-000004 S$200.00, due 12/01/2027" ])
    expect(described_class.status(timing: "month", today: d.("2027-01-20"), inv: ag).to_h).to eq(key: "invoiced", label: "Invoiced", tone: "danger", sub: "Invoice INV-2027-000004: Overdue")
  end

  it "describes When They Pay" do
    expect([ described_class.text("before", 0), described_class.text("month", 30), described_class.text("booking", 0) ])
      .to eq([ "Before the trip: due 7 days after the invoice, no later than 3 days before the first trip", "After the trip, monthly, 30 days",
               "After the trip, per booking, due on receipt" ])
  end
end
