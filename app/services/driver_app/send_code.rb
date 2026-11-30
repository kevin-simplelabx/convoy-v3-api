# Sign in, step 1: a one-time code for a mobile number (recorded; not sent until SMS is set up). The number must start
# with "+" (the region's dial code). At most 5 codes an hour per mobile (see OtpLimits). Returns { phone, phone_display,
# new_account, expires_in } — a new account is created by the first correct code.
module DriverApp
  class SendCode < ApplicationService
    def initialize(phone:, country:, ip: nil)
      @phone = DriverApp.phone!(phone)
      @country = DriverApp.country!(country)
      @ip = ip
    end

    def call
      DriverCode.issue!(purpose: :sign_in, target: @phone, ip: @ip)
      { phone: @phone, phone_display: Phonelib.parse(@phone).international, new_account: !DriverAccount.exists?(phone: @phone),
        expires_in: DriverCode::TTL.to_i }
    end
  end
end
