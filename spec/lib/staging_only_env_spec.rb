require "rails_helper"

RSpec.describe StagingOnlyEnv do
  it "refuses staging-only settings on a production host" do
    expect { described_class.check!(env: { "MAIL_ONLY_TO" => "convoy.sg", "APP_OTP_CODE" => "123456" }, production: true) }
      .to raise_error(RuntimeError, /MAIL_ONLY_TO, APP_OTP_CODE/)
  end

  it "refuses every staging shortcut of config/deploy.staging.yml" do
    env = %w[PORTAL_SHOW_CODE DRIVER_SHOW_CODE STAFF_ACCESS_SHOW_LINK OTP_LIMITS_OFF SAMPLE_DATA].index_with("1")
      .merge("CORS_ALLOW_LOCALHOST" => "true")
    expect { described_class.check!(env:, production: true) }
      .to raise_error(RuntimeError, /PORTAL_SHOW_CODE, DRIVER_SHOW_CODE, STAFF_ACCESS_SHOW_LINK, OTP_LIMITS_OFF, SAMPLE_DATA, CORS_ALLOW_LOCALHOST/)
  end

  it "allows them on staging and outside production" do
    env = { "MAIL_ONLY_TO" => "convoy.sg", "APP_OTP_CODE" => "123456" }
    expect { described_class.check!(env: env.merge("APP_ENV" => "staging"), production: true) }.not_to raise_error
    expect { described_class.check!(env:, production: false) }.not_to raise_error
  end

  it "boots production without them" do
    expect { described_class.check!(env: { "APP_HOST" => "api.convoy.sg" }, production: true) }.not_to raise_error
  end
end
