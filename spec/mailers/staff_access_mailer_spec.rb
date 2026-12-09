require "rails_helper"

RSpec.describe StaffAccessMailer do
  it "emails the client contact the single-use confirmation link" do
    row = ClientEmailDomain.new(company: Company.new(name: "SimpleDrive"), domain: "google.com",
                                contact_name: "Alex Wong", contact_email: "alex.wong@google.com")
    mail = described_class.confirm(row, "tok123")
    url = StaffAccess.confirm_url("tok123")

    expect(mail.to).to eq([ "alex.wong@google.com" ])
    expect(mail.subject).to eq("Confirm @google.com for SimpleDrive in the Convoy App")
    expect(mail.text_part.body.to_s).to include("Hi Alex Wong,", "everyone with an email at google.com", url, "7 days")
    expect(mail.html_part.body.to_s).to include(%(href="#{url}"), "<strong>google.com</strong>")
  end
end
