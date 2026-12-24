# Log In, Email tab: the personal email and the password, then Admit (the session, or the new-phone code to the mobile).
# Answers, in this order: no_account (no account has the email), work_email (it is a work email: Work tab, no password),
# no_password (none set yet: log in with the mobile, or Forgot Password sets one), wrong_password.
# Returns { signed_in: [token, jwt] } or { new_device: answer }.
module ConvoyApp
  class EmailLogIn < ApplicationService
    def initialize(email:, password:, device:, ip: nil)
      @target = Target.call(kind: "email", value: email)
      @password = password.to_s
      @device = device
      @ip = ip
    end

    def call
      identity = AppIdentity.find_by(kind: "email", value: @target.value) or ConvoyApp.no_account!(@target.display)
      raise Error.new("This is a work email. Use the Work tab to log in", code: "work_email", field: :email) if identity.work?

      account = identity.app_account
      unless account.password_set?
        raise Error.new(account.mobile ? "No password set yet. Log in with your mobile number" : "No password set yet. Tap Forgot Password to set one",
                        code: "no_password", field: :password)
      end
      unless account.valid_password?(@password)
        raise Error.new("Wrong password. Try again or tap Forgot Password", code: "wrong_password", field: :password, details: { password: [ "is wrong" ] })
      end

      Admit.call(account:, method: :password, via: "email", device: @device, ip: @ip)
    end
  end
end
