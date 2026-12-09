require "rails_helper"

RSpec.describe DriverMailer do
  it "emails the one-time code with the line for its purpose" do
    mail = described_class.code("eric.pang@gmail.com", "482913", "new_device")
    expect(mail.to).to eq([ "eric.pang@gmail.com" ])
    expect(mail.subject).to eq("482913 is your Convoy Driver code")
    expect(mail.text_part.body.to_s).to include("logging in on a new phone", "482913", "30 minutes")
    expect(mail.html_part.body.to_s).to include("logging in on a new phone", "482913")
  end

  it "has its own first line for every purpose" do
    lines = DriverMailer::PURPOSES.map do |purpose|
      described_class.code("eric.pang@gmail.com", "482913", purpose).text_part.body.to_s.lines.first.strip
    end
    expect(lines).to all(start_with("Enter this code").or(start_with("Your Convoy Driver account")))
    expect(lines.uniq.size).to eq(DriverMailer::PURPOSES.size)
  end

  it "refuses an unknown purpose" do
    expect { described_class.code("eric.pang@gmail.com", "482913", "other").body }.to raise_error(ArgumentError)
  end
end
