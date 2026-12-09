require "rails_helper"

RSpec.describe MailGuard do
  def with_only_to(value)
    old = ENV["MAIL_ONLY_TO"]
    ENV["MAIL_ONLY_TO"] = value
    yield
  ensure
    ENV["MAIL_ONLY_TO"] = old
  end

  it "lets every address through when MAIL_ONLY_TO is unset" do
    with_only_to(nil) { expect(described_class.allowed?("rachel.tan@gmail.com")).to be(true) }
  end

  it "keeps only the listed domains and full addresses" do
    with_only_to("simplelabx.io, ops@convoy.sg") do
      expect(described_class.allowed?("Kevin@SimpleLabX.io")).to be(true)
      expect(described_class.allowed?("ops@convoy.sg")).to be(true)
      expect(described_class.allowed?("dispatch@convoy.sg")).to be(false)
      expect(described_class.allowed?("rachel.tan@gmail.com")).to be(false)
    end
  end

  it "does not deliver a message with no allowed address" do
    with_only_to("simplelabx.io") do
      mail = AppMailer.delete_requested("rachel.tan@gmail.com", Date.new(2027, 1, 3))
      mail.deliver_now
      expect(mail.perform_deliveries).to be(false)
    end
  end
end
