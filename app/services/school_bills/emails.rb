# School Bus emails to a family's Billing Contact (SchoolMailer): E13a when a family bill is issued, E13b overdue
# reminders (1, 7 and 14 days past the due date and grace days) and E13c the monthly statement, sent by
# SchoolBillEmailsJob. Bills paid by the school go to its Client Portal, not here.
module SchoolBills
  module Emails
    REMINDER_DAYS = [ 1, 7, 14 ].freeze

    module_function

    # The address of a family bill: its Billing Contact (bill_to_email), else the family's first guardian email.
    def to(bill)
      return if bill.payer != "family"

      bill.bill_to_email.presence || bill.family&.guardians&.find { it.email.present? }&.email
    end

    # E13a for these issued bills, once the surrounding transaction commits.
    def issued(bills)
      ids = Array(bills).select { it.issued? && to(it) }.map(&:id)
      ActiveRecord.after_all_transactions_commit { ids.each { SchoolMailer.bill(SchoolBill.find(it)).deliver_later } } if ids.any?
    end

    # E13b: every family bill of the company still owed on day 1, 7 or 14 past due + grace, once per bill and day.
    def remind(today: Date.current)
      bills = SchoolBill.issued.where(payer: "family", due_on: ...today).includes(:school, :lines, :waivers, :school_rider, family: :guardians, payments: [], notes: [])
      policies = Calc.policies(bills.map(&:school_id).uniq, today:)
      bills.count do |bill|
        calc = Calc.call(bill, policy: policies[bill.school_id], today:)
        address = to(bill)
        next false unless address && calc.overdue? && REMINDER_DAYS.include?(calc.days_overdue)

        EmailSend.once(kind: "school_reminder", record: bill, key: calc.days_overdue, to: address) { SchoolMailer.reminder(bill, today).deliver_later }
      end
    end

    # E13c on the 1st: last month's statement to each family with a bill, a payment or a note in the month, or a balance
    # still owed at its end. Once per family and month.
    def statements(today: Date.current)
      month = today.prev_month.beginning_of_month
      families = Family.where(id: SchoolBill.issued.where(payer: "family").select(:family_id)).includes(:school, :guardians, :company)
      families.count do |family|
        bill = SchoolBill.issued.where(family:, payer: "family").order(:id).last
        address = to(bill)
        statement = MonthStatement.call(family, month)
        next false unless address && statement

        EmailSend.once(kind: "school_statement", record: family, key: month.iso8601, to: address) do
          SchoolMailer.statement(family, address, month, statement).deliver_later
        end
      end
    end
  end
end
