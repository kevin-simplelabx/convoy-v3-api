# Preview at /rails/mailers (development), on the seeded SimpleDrive data.
class SchoolMailerPreview < ActionMailer::Preview
  def bill = SeededPreview.with { SchoolMailer.bill(family_bill) }
  def reminder = SeededPreview.with { SchoolMailer.reminder(family_bill, Date.current + 60) }

  def statement
    SeededPreview.with do
      family = Family.where(id: SchoolBill.issued.select(:family_id)).first!
      month = Date.current.beginning_of_month
      SchoolMailer.statement(family, "parent@example.com", month, SchoolBills::MonthStatement.call(family, month) || { opening: 0, closing: 0, lines: [] })
    end
  end

  private

  def family_bill = SchoolBill.issued.where(payer: "family", kind: %w[period first]).includes(family: :guardians).find { SchoolBills::Emails.to(it) }
end
