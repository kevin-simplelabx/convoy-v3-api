# Extra Verification ("New device detected"): an account with a verified email that signs in on a phone it has not used
# before gets a code by email after the mobile code or password. The answer carries a pending token (signed, 30 minutes,
# this account and phone only, void once the password changes) that the app sends back with the code (finish) or to ask
# for a new code (resend). Accounts without a verified email are not asked (the mobile code alone, as before).
module DriverApp
  module NewDevice
    module_function

    def verifier = Rails.application.message_verifier(:driver_new_device)

    def needed?(account, device) = account.email_verified? && DriverPhone.find_for(account, device.id).nil?

    # Sends the email code. Returns the app's answer { next, email_masked, pending_token, expires_in (+ dev_code) }.
    def start(account:, method:, device:, ip: nil)
      token = verifier.generate({ "a" => account.id, "m" => method.to_s, "d" => device.to_h, "fp" => fingerprint(account) },
                                expires_in: DriverCode::TTL)
      answer(account, token, ip)
    end

    # A new code for a pending token (older codes stop working).
    def resend(token:, ip: nil)
      account, = read!(token)
      answer(account, token, ip)
    end

    # The code from the email: signs in (the phone is now known). Returns [token, jwt].
    def finish(token:, code:)
      account, method, device = read!(token)
      DriverCode.verify!(purpose: :new_device, target: account.email, code:)
      IssueToken.call(account:, method:, device:)
    end

    def answer(account, token, ip)
      _record, code = DriverCode.issue!(purpose: :new_device, target: account.email, account:, ip:)
      DriverMailer.code(account.email, code, "new_device").deliver_later
      { next: "new_device", email_masked: account.email_masked, pending_token: token, expires_in: DriverCode::TTL.to_i,
        **DriverApp.dev_code(code) }
    end

    def read!(token)
      data = verifier.verified(token.to_s)
      account = data && DriverAccount.find_by(id: data["a"])
      unless account&.email_verified? && ActiveSupport::SecurityUtils.secure_compare(data["fp"].to_s, fingerprint(account))
        raise ApplicationService::Error.new("This sign-in has expired. Log in again", code: "sign_in_expired")
      end

      [ account, data["m"], DriverApp::Device.from_h(data["d"]) ]
    end

    # Changes when the password or the email changes, so older pending tokens stop working.
    def fingerprint(account) = Digest::SHA256.hexdigest("#{account.id}:#{account.encrypted_password}:#{account.email}")[0, 16]
  end
end
