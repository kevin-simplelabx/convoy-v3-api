require "rails_helper"

# The bill statuses and totals in SQL must say what SchoolBills::Calc says for each bill.
RSpec.describe SchoolBillList do
  let(:company) { create(:company) }
  let(:today) { Date.new(2027, 1, 20) }
  let(:school) { School.create!(name: "St. Stephen's School") }

  around { |example| travel_to(Time.zone.local(2027, 1, 20, 9, 0)) { within_tenant(company) { example.run } } }

  def bill(name, total: 100, due_on: today + 7, paid: [], voided_paid: nil, waive: {}, notes: [], **attrs)
    b = SchoolBill.create!({ school:, status: "issued", number: "INV-#{name}", bill_to: name, issued_on: today - 30, due_on:,
                             subtotal: total, total: }.merge(attrs))
    paid.each { b.payments.create!(paid_on: today, amount: it) }
    b.payments.create!(paid_on: today, amount: voided_paid, voided_at: Time.current) if voided_paid
    waive.each { |kind, amount| b.waivers.create!(kind: kind.to_s, amount:, reason: "x") }
    notes.each_with_index do |(type, amount, use, voided), i|
      SchoolDocument.create!(school:, school_bill: b, doc_type: type, number: "#{type}-#{name}-#{i}", issued_on: today, total: amount,
                             credit_use: use, voided_at: (Time.current if voided))
    end
    b
  end

  before { Policies::Publish.call(school, Policies.default.merge(effective_on: today), user: create(:user, company:)) }

  it "gives every bill the status, the counts and the totals Calc gives" do
    grace = school.policy_versions.in_use_on(today).late_grace_days
    bill("due")
    bill("last-grace-day", due_on: today - grace)
    bill("late", due_on: today - grace - 1)
    bill("late-part", due_on: today - 40, paid: [ 30 ])
    bill("part", paid: [ 30 ])
    bill("paid", paid: [ 60, 40 ], due_on: today - 40)
    bill("voided-payment", voided_paid: 100, due_on: today - 40)
    bill("credited", notes: [ [ "cn", 100, "reduce" ] ])
    bill("carried", notes: [ [ "cn", 100, "carry" ] ])
    bill("void-note", notes: [ [ "cn", 100, "reduce", true ] ])
    bill("debit", paid: [ 100 ], notes: [ [ "dn", 20 ] ], due_on: today - 40)
    bill("waived", waive: { other: 100 })
    bill("late-waived", due_on: today - 40, waive: { late: 5 })
    bill("zero", total: 0)
    bill("draft", status: "draft", number: nil)

    list = described_class.new(school, today:)
    all = list.calc(list.rows.to_a)
    expect(all.size).to eq(14)
    described_class::STATUSES.each do |status|
      sql = described_class.new(school, status:, today:).rows.map(&:bill_to)
      ruby = all.select { status == "Overdue" ? it.overdue : it.status == status }.map { it.bill.bill_to }
      expect(sql).to match_array(ruby), status
    end
    expect(list.counts).to eq({ "all" => all.size }.merge(described_class::STATUSES.index_with { |s| all.count { it.status == s } }))
    expect(all.map(&:status).uniq).to match_array(described_class::STATUSES)

    over = all.select(&:overdue)
    expect(over.sum(&:late)).to be_positive
    expect(list.kpis).to eq(billed: all.sum(0.to_d) { it.bill.total + it.debited }, bills: all.size, collected: all.sum(0.to_d, &:paid),
                            outstanding: all.sum(0.to_d, &:owed), not_paid: all.count { it.owed > 0 }, overdue: over.sum(0.to_d, &:owed),
                            overdue_bills: over.size, credited: all.sum(0.to_d) { it.credited + it.late_waived })
    expect(list.overdue.map { it.bill.bill_to }).to match_array(over.map { it.bill.bill_to })
  end

  it "searches number, bill to (or the family's or school's name), code and lines" do
    family = school.families.create!(code: "F9", name: "Koh Family")
    by_family = bill("fam", family:, bill_to: nil)
    by_school = bill("sch", bill_to: nil, bill_to_code: "MC-7")
    by_school.lines.create!(description: "Ben | 2-way", amount: 100)
    find = ->(q) { described_class.new(school, q:, today:).rows.map(&:id) }
    expect(find.("koh")).to eq([ by_family.id ])
    expect(find.("stephen")).to eq([ by_school.id ])
    expect(find.("mc-7")).to eq([ by_school.id ])
    expect(find.("ben |")).to eq([ by_school.id ])
    expect(find.("INV-fam")).to eq([ by_family.id ])
    expect(find.("100%")).to eq([])
  end
end
