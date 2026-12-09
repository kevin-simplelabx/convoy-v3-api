# 09:00 every day: overdue reminders (E13b) for every company's family bills, and on the 1st last month's statements
# (E13c). Each goes out once (email_sends).
class SchoolBillEmailsJob < ApplicationJob
  queue_as :default

  def perform
    Company.active.find_each do |c|
      ActsAsTenant.with_tenant(c) do
        Time.use_zone(c.timezone) do
          today = Date.current
          SchoolBills::Emails.remind(today:)
          SchoolBills::Emails.statements(today:) if today.day == 1
        end
      end
    end
  end
end
