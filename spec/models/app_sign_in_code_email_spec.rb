require "rails_helper"

RSpec.describe AppSignInCode do
  include ActiveJob::TestHelper

  it "emails a code sent to an email" do
    expect { described_class.issue!("rachel.tan@gmail.com", purpose: :sign_up) }
      .to have_enqueued_mail(AppMailer, :code).with("rachel.tan@gmail.com", "123456", "sign_up")
  end

  it "sends nothing for a code to a mobile" do
    expect { described_class.issue!("+6591882045", purpose: :login) }.not_to have_enqueued_mail
  end

  it "uses a random email code in production unless APP_OTP_CODE fixes it" do
    allow(Rails.env).to receive(:production?).and_return(true)
    stub_const("ENV", ENV.to_h.except("APP_OTP_CODE"))
    codes = Array.new(5) { ConvoyApp.email_code }
    expect(codes).to all(match(/\A\d{6}\z/))
    expect(codes.uniq.size).to be > 1

    stub_const("ENV", ENV.to_h.merge("APP_OTP_CODE" => "123456"))
    expect(ConvoyApp.email_code).to eq("123456")
  end

  it "checks the random code it emailed" do
    allow(ConvoyApp).to receive(:email_code).and_return("482913")
    record = described_class.issue!("rachel.tan@gmail.com", purpose: :sign_up)
    expect { described_class.check!("rachel.tan@gmail.com", "123456", purpose: :sign_up) }.to raise_error(ApplicationService::Error)
    described_class.check!("rachel.tan@gmail.com", "482913", purpose: :sign_up)
    expect(record.reload.used_at).to be_present
  end
end
