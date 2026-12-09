require "rails_helper"

RSpec.describe UserMailer do
  it "sends the Set a New Password link (E8)" do
    mail = described_class.reset_password(build(:user, name: "Kevin Tan", email: "kevin@simpledrive.sg"), "abc123")
    expect(mail.to).to eq([ "kevin@simpledrive.sg" ])
    expect(mail.subject).to eq("Reset your Convoy OS password")
    expect(mail.text_part.body.to_s).to include("Hi Kevin Tan", "https://os.convoy.sg/reset-password?token=abc123", "60 minutes")
    expect(mail.html_part.body.to_s).to include("https://os.convoy.sg/reset-password?token=abc123")
  end
end
