# School Bus emails to a family's Billing Contact (SchoolBills::Emails.to): a bill issued (E13a), an overdue reminder
# (E13b) and the monthly statement (E13c). Sent as "<company> via Convoy"; Pay Now / View Statement open the Convoy App.
class SchoolMailer < ApplicationMailer
  # E13a: a family bill was issued (period bill or the first invoice of an accepted request).
  def bill(bill)
    bill_fields(bill)
    @total = MailFormat.money(bill.total)
    designed_mail to: SchoolBills::Emails.to(bill), company: bill.company
  end

  # E13b: still owed after the due date and the grace days; total = what is owed today, late fee included.
  def reminder(bill, today)
    calc = SchoolBills::Calc.call(bill, policy: bill.school.policy_versions.in_use_on(today), today:)
    bill_fields(bill)
    @days_overdue = calc.days_overdue
    @late_fee = calc.late.positive? ? MailFormat.money(calc.late) : nil
    @total = MailFormat.money(calc.owed)
    designed_mail to: SchoolBills::Emails.to(bill), company: bill.company
  end

  # E13c: a family's statement for a month (SchoolBills::MonthStatement).
  def statement(family, to, month, statement)
    @parent_name = parent_name(family, to)
    @period = month.strftime("%b %Y")
    @opening_balance = MailFormat.money(statement[:opening])
    @lines = statement[:lines].map { { date: MailFormat.date(it[:date]), description: it[:details], amount: MailFormat.money(it[:amount]) } }
    @closing_balance = MailFormat.money(statement[:closing])
    @statement_url = WebLinks.url(:app, "/fees")
    designed_mail to:, company: family.company
  end

  private

  def bill_fields(bill)
    @parent_name = parent_name(bill.family, SchoolBills::Emails.to(bill)) || bill.to_name
    @school = bill.school.name
    @children = bill.lines.filter_map(&:child_name).uniq.join(", ").presence || bill.school_rider&.name
    @period = bill.period_label
    @bill_no = bill.number
    @subtotal = MailFormat.money(bill.subtotal)
    @gst = MailFormat.money(bill.gst_amount)
    @due_date = MailFormat.date(bill.due_on)
    @pay_url = WebLinks.url(:app, "/fees/invoices/#{bill.id}")
  end

  def parent_name(family, email)
    family&.guardians&.find { it.email.to_s.casecmp?(email.to_s) }&.name.presence || family&.name
  end
end
