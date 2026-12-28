require "rails_helper"

# Port of the "Cancellations" tests in the V3 prototype (logic/tests.js, logic/cancel.js).
RSpec.describe Cancellations do
  let(:default) { described_class::DEFAULT }
  let(:fixed) { [ described_class::Tier.hours(24, amount: 50), described_class::Tier.hours(2, pct: 100) ] }
  let(:g9) { described_class::Gst.new(on: true, rate: 9.to_d, mode: "excl") }

  def at(s) = Time.zone.parse(s)
  def fee(tiers, cancel_at, confirmed: true) = described_class.fee_for(tiers, date: Date.new(2027, 1, 15), time: 510, price: 200, confirmed:, at: at(cancel_at))

  it "default policy: free 48 hours or more before, 50% less than 48 hours before, full on the day" do
    expect([ fee(default, "2027-01-12 09:00").fee, fee(default, "2027-01-13 09:00").fee, fee(default, "2027-01-14 23:00").text,
             fee(default, "2027-01-15 06:00").fee, fee(default, "2027-01-15 06:00").text, fee(default, "2027-01-12 09:00").text ])
      .to eq([ 0, 100, "50%, less than 48 hours before", 200, "Full, on the day", "Free, 48 hours or more before" ])
  end

  it "is free exactly 48 hours before, and always free when not confirmed" do
    expect([ fee(default, "2027-01-13 08:30").fee, fee(default, "2027-01-15 07:00", confirmed: false).fee ]).to eq([ 0, 0 ])
    expect(fee(default, "2027-01-15 07:00", confirmed: false).text).to eq("Free, not confirmed yet")
  end

  it "uses the tier closest to pick-up; a fixed admin fee; earlier than every tier is free" do
    expect([ fee(fixed, "2027-01-14 20:00").fee, fee(fixed, "2027-01-14 20:00").text, fee(fixed, "2027-01-15 07:00").fee, fee(fixed, "2027-01-13 07:00").fee ])
      .to eq([ 50, "S$50.00 admin fee, less than 24 hours before", 200, 0 ])
  end

  it "counts on the day from midnight, not from 24 hours before" do
    early = described_class.fee_for(default, date: Date.new(2027, 1, 15), time: 23 * 60, price: 100, confirmed: true, at: at("2027-01-15 00:05"))
    eve = described_class.fee_for(default, date: Date.new(2027, 1, 15), time: 23 * 60, price: 100, confirmed: true, at: at("2027-01-14 23:55"))
    expect([ early.text, eve.text ]).to eq([ "Full, on the day", "50%, less than 48 hours before" ])
  end

  it "writes the policy sentence for customers, with GST" do
    expect(described_class.policy_text(default))
      .to eq("Free if cancelled 48 hours or more before pick-up; 50% of the trip price if less than 48 hours before; the full price on the day of the trip.")
    expect(described_class.policy_text(fixed, gst: true))
      .to eq("Free if cancelled 24 hours or more before pick-up; a S$50.00 admin fee if less than 24 hours before; " \
             "the full price if less than 2 hours before. Fees include GST.")
  end

  it "says what can be cancelled: not confirmed now, confirmed a request, under way / done / already asked not" do
    trip = { date: Date.new(2027, 1, 15), time: 510 }
    now = at("2027-01-10 09:00")
    results = [
      described_class.can_cancel(**trip, confirmed: false, now:), described_class.can_cancel(**trip, confirmed: true, now:),
      described_class.can_cancel(**trip, confirmed: true, state: "live", now:), described_class.can_cancel(**trip, confirmed: true, state: "done"),
      described_class.can_cancel(**trip, confirmed: true, state: "requested"), described_class.can_cancel(**trip, confirmed: true, now: at("2027-01-15 08:31"))
    ]
    expect(results.map { it.mode == "no" ? it.why : it.mode }).to eq(%w[now request live done requested live])
  end

  it "works out fee_type and billing: refund the balance, full refund, still due, next invoice" do
    expect([ described_class.fee_type(100, 100), described_class.fee_type(100, 40), described_class.fee_type(100, 0), described_class.fee_type(0, 0) ])
      .to eq(%w[policy reduced waived none])
    expect([ described_class.billing(100, 300).billing, described_class.billing(100, 300).refund, described_class.billing(0, 300).billing,
             described_class.billing(100, 60).due, described_class.billing(100, nil).billing, described_class.billing(0, nil).billing ])
      .to eq([ "refund", 200, "refund_full", 40, "next_invoice", "none" ])
  end

  it "adds and takes off GST; Accounting Steps for a prepaid booking: credit note, fee invoice, apply, refund the rest" do
    steps = described_class.accounting_steps(value: 327, fee: 163.5, paid: 327, gst: g9, who: "Dr Rachel Lim",
                                             lines: [ "Cancellation fee, 15 Jan 08:30 trip, 50%, less than 48 hours before" ])
    expect([ described_class.incl(300, g9), described_class.excl(163.5, g9), steps[:steps].size, steps[:steps][0].start_with?("Credit note"),
             steps[:steps][1].include?("S$150.00 + GST S$13.50"), steps[:billing].refund ]).to eq([ 327, 150, 4, true, true, 163.5 ])
    expect(described_class.accounting_steps(value: 327, fee: 0, paid: nil, gst: g9)[:billing].billing).to eq("none")
  end

  it "puts the fee on the next invoice for a postpaid booking, with a credit note when a trip was already invoiced" do
    steps = described_class.accounting_steps(value: 200, fee: 109, paid: nil, gst: g9, who: "DBS Bank", lines: [ "x" ], invoiced: true)[:steps]
    expect(steps).to eq([ "Add the cancellation fee to DBS Bank’s next invoice: S$100.00 + GST S$9.00 (standard-rated). Line: x",
                          "A cancelled trip was already invoiced: raise a credit note for it (S$200.00)." ])
  end

  it "splits a reduced total over the trips by their policy fees, cents on the last" do
    expect(described_class.split(30, [ { fee: 50, price: 100 }, { fee: 50, price: 100 } ])).to eq([ 15, 15 ])
    expect(described_class.split(10, [ { fee: 1, price: 1 }, { fee: 1, price: 1 }, { fee: 1, price: 1 } ])).to eq([ 3.33, 3.33, 3.34 ])
    expect(described_class.split(10, [ { fee: 0, price: 300 }, { fee: 0, price: 100 } ])).to eq([ 7.5, 2.5 ])
  end

  it "writes the fee line" do
    expect(described_class.fee_line(Date.new(2027, 1, 15), 510, "50%, less than 48 hours before"))
      .to eq("Cancellation fee, 15 Jan 8:30\u00a0AM trip, 50%, less than 48 hours before")
  end
end
