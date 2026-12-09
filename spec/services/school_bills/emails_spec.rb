require "rails_helper"

# School Bus emails to the family's Billing Contact: E13a on issue, E13b on days 1 / 7 / 14 overdue (due + 7 grace days,
# S$20 late fee), E13c on the 1st with last month's lines. Sent once each (email_sends).
RSpec.describe SchoolBills::Emails do
  include ActiveJob::TestHelper

  let(:company) { create(:company, name: "SimpleDrive", ops_email: "ops@simpledrive.sg") }
  let(:user) { create(:user, company:) }
  let!(:f) do
    travel_to Time.zone.local(2026, 12, 9, 9, 0)
    within_tenant(company) do
      school = School.create!(name: "St. Stephen's School", lat: 1.3138, lng: 103.9283)
      Policies::Publish.call(school, Policies.default.merge(effective_on: Date.current), user:)
      family = school.families.create!(code: "F001", name: "Tan Family")
      family.guardians.create!(first_name: "Rachel", last_name: "Tan", name_order: "first", email: "rachel.tan@gmail.com")
      bill = SchoolBill.create!(school:, family:, kind: "period", status: "issued", number: "INV-2027-000031", payer: "family",
                                period_label: "Term 1 2027", issued_on: Date.new(2027, 1, 2), due_on: Date.new(2027, 1, 15),
                                subtotal: 620, gst_rate: 9, gst_amount: 55.8, total: 675.8, bill_to: "Tan Family", bill_to_email: "rachel.tan@gmail.com")
      bill.lines.create!(description: "Ethan | 2-way", child_name: "Ethan Tan", amount: 310)
      bill.lines.create!(description: "Lucas | 2-way", child_name: "Lucas Tan", amount: 310)
      { school:, family:, bill: }
    end
  end
  let(:bill) { f[:bill] }

  before { travel_to Time.zone.local(2026, 12, 9, 9, 0) }

  def mails = ActionMailer::Base.deliveries
  def text(mail) = mail.text_part.body.to_s

  it "sends E13a once the issue commits, as the company via Convoy" do
    within_tenant(company) { perform_enqueued_jobs { ApplicationRecord.transaction { described_class.issued([ bill ]) } } }
    mail = mails.sole
    expect(mail.to).to eq([ "rachel.tan@gmail.com" ])
    expect(mail[:from].to_s).to eq("SimpleDrive via Convoy <no-reply@convoy.sg>")
    expect(mail.reply_to).to eq([ "ops@simpledrive.sg" ])
    expect(mail.subject).to eq("School bus bill INV-2027-000031 — St. Stephen's School Term 1 2027")
    expect(text(mail)).to include("Hi Rachel Tan", "Ethan Tan, Lucas Tan", "S$620.00", "S$55.80", "S$675.80", "15 Jan 2027",
                                  "https://app.convoy.sg/fees/invoices/#{bill.id}")
  end

  it "falls back to the first guardian email when the bill has no Billing Contact email" do
    within_tenant(company) do
      bill.update!(bill_to_email: nil)
      perform_enqueued_jobs { described_class.issued([ bill ]) }
    end
    expect(mails.sole.to).to eq([ "rachel.tan@gmail.com" ])
  end

  it "skips bills the school pays and drafts" do
    within_tenant(company) do
      bill.update!(payer: "school")
      perform_enqueued_jobs { described_class.issued([ bill ]) }
    end
    expect(mails).to be_empty
  end

  it "reminds on days 1, 7 and 14 past due and grace, once each, with the late fee in the total" do
    sent = ->(date) { within_tenant(company) { perform_enqueued_jobs { described_class.remind(today: date) } } }
    expect(sent.(Date.new(2027, 1, 22))).to eq(0) # last grace day
    expect(sent.(Date.new(2027, 1, 23))).to eq(1)
    expect(sent.(Date.new(2027, 1, 23))).to eq(0)
    expect(sent.(Date.new(2027, 1, 25))).to eq(0)
    mail = mails.sole
    expect(mail.subject).to eq("Reminder: bill INV-2027-000031 is overdue")
    expect(text(mail)).to include("1 days ago", "Late Fee: S$20.00", "Total (incl. late fee): S$695.80")

    expect(sent.(Date.new(2027, 1, 29))).to eq(1)
    within_tenant(company) { bill.payments.create!(amount: 695.8, paid_on: Date.new(2027, 1, 30), method: "PayNow") }
    expect(sent.(Date.new(2027, 2, 5))).to eq(0)
    expect(within_tenant(company) { EmailSend.where(kind: "school_reminder").pluck(:key) }).to contain_exactly("1", "7")
  end

  it "sends last month's statement on the 1st, once" do
    within_tenant(company) { bill.payments.create!(amount: 675.8, paid_on: Date.new(2027, 1, 5), method: "PayNow") }
    run = -> { within_tenant(company) { perform_enqueued_jobs { described_class.statements(today: Date.new(2027, 2, 1)) } } }
    expect(run.()).to eq(1)
    expect(run.()).to eq(0)
    mail = mails.sole
    expect(mail.subject).to eq("Your school bus statement for Jan 2027")
    expect(text(mail)).to include("Opening Balance: S$0.00", "INV-2027-000031 | Term 1 2027  S$675.80", "-S$675.80", "Closing Balance: S$0.00")

    # nothing in February and nothing owed: no March statement
    expect(within_tenant(company) { described_class.statements(today: Date.new(2027, 3, 1)) }).to eq(0)
  end
end
