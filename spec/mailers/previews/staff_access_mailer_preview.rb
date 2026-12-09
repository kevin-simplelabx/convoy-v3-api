# Preview at /rails/mailers/staff_access_mailer (development).
class StaffAccessMailerPreview < ActionMailer::Preview
  def confirm
    row = ClientEmailDomain.new(company: Company.new(name: "SimpleDrive"), domain: "google.com",
                                contact_name: "Alex Wong", contact_email: "alex.wong@google.com")
    StaffAccessMailer.confirm(row, "abc123")
  end
end
