require "rails_helper"

RSpec.describe AppMailer do
  it "emails the one-time code with its own first line per purpose" do
    mail = described_class.code("rachel.tan@gmail.com", "482913", "sign_up")
    expect(mail.to).to eq([ "rachel.tan@gmail.com" ])
    expect(mail.subject).to eq("482913 is your Convoy code")
    expect(mail.text_part.body.to_s).to include("Welcome to Convoy", "482913", "10 minutes")

    lines = AppMailer::CODE_PURPOSES.map { described_class.code("a@b.co", "1", it).text_part.body.to_s.lines.first.strip }
    expect(lines.uniq.size).to eq(AppMailer::CODE_PURPOSES.size)
    expect { described_class.code("a@b.co", "1", "login").body }.to raise_error(ArgumentError)
  end

  it "tells the account its mobile number moved to another account" do
    mail = described_class.identity_moved("rachel.tan@gmail.com", "+65 9188 2045")
    expect(mail.to).to eq([ "rachel.tan@gmail.com" ])
    expect(mail.subject).to eq("+65 9188 2045 moved off your Convoy account")
    expect(mail.text_part.body.to_s).to include("+65 9188 2045 was verified on another Convoy account")
  end

  it "tells the old email that the email was changed" do
    mail = described_class.email_changed("rachel.tan@gmail.com", "rachel.t@outlook.com")
    expect(mail.to).to eq([ "rachel.tan@gmail.com" ])
    expect(mail.subject).to eq("The email of your Convoy account was changed")
    expect(mail.text_part.body.to_s).to include("now uses rachel.t@outlook.com instead of rachel.tan@gmail.com")
  end

  it "gives the deletion date" do
    mail = described_class.delete_requested("rachel.tan@gmail.com", Date.new(2027, 1, 3))
    expect(mail.to).to eq([ "rachel.tan@gmail.com" ])
    expect(mail.subject).to eq("Your Convoy account will be deleted")
    expect(mail.text_part.body.to_s).to include("removed on 3 Jan 2027")
    expect(ActionView::Base.full_sanitizer.sanitize(mail.html_part.body.to_s)).to include("removed on 3 Jan 2027")
  end
end
