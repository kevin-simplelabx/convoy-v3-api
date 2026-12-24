# Log In With Face ID / Fingerprint (same scheme as the Driver app, BiometricKey): the phone keeps a private key behind
# its biometrics; the server keeps the public key on the phone's row (AppPhone) and logs in whoever signs a fresh challenge
# with it. Per phone, off for a new phone until turned on.
# - turn_on: right after a code or password log-in (AppJwt#fresh?: the offer after Create Account), else with the password
#   or a "Confirm it is you" code (send_code) (R6). One key per phone: another account's key on the same phone ends.
# - turn_off: this phone. Also ended by a password change (other phones), a reset (every phone), Delete Account.
# - challenge(device_id) → sign_in(device, challenge, signature): the phone is known, so no new-phone code.
module ConvoyApp
  module Biometric
    module_function

    NOT_ON = "Face ID is not on for this phone yet. Log in with your mobile, email or work email; you can turn it on after".freeze

    # The code for "Confirm it is you": to the mobile, else the personal email, else a work email.
    def contact(account) = account.mobile || account.personal_email || account.work_emails.first

    # Returns { sent_to { kind, display }, expires_in }.
    def send_code(jwt:, ip: nil)
      to = contact(jwt.app_account) or raise ApplicationService::Error.new("Add a mobile number or an email to your account first", code: "contact_needed")
      AppSignInCode.issue!(to.value, purpose: :confirm, account: jwt.app_account, ip:)
      { sent_to: { kind: to.kind, display: to.display }, expires_in: AppSignInCode::TTL.to_i }
    end

    def turn_on(jwt:, public_key:, password: nil, code: nil)
      phone = jwt.app_phone or raise ApplicationService::Error.new("Log in again on this phone first, then turn on Face ID", code: "login_needed")
      confirm!(jwt, password:, code:) unless jwt.fresh?
      unless AppPhone.public_key(public_key)
        raise ApplicationService::Error.new("This key cannot be used. Try turning on Face ID again", code: "invalid", field: :public_key, details: { public_key: [ "is not an EC P-256 public key" ] })
      end

      AppPhone.transaction do
        AppPhone.with_biometric.where(device_digest: phone.device_digest).where.not(id: phone.id).find_each(&:biometric_off!)
        phone.biometric_on!(public_key)
      end
      phone
    end

    def turn_off(jwt:) = jwt.app_phone&.biometric_off!

    # The password when one is set and sent, else the confirm code; confirm_needed when neither is sent.
    def confirm!(jwt, password:, code:)
      account = jwt.app_account
      if password.present?
        return if account.password_set? && account.valid_password?(password.to_s)

        raise ApplicationService::Error.new("Wrong password. Check it and try again", code: "wrong_password", field: :password, details: { password: [ "is wrong" ] })
      end
      raise ApplicationService::Error.new("Confirm it is you first with your password or a code", code: "confirm_needed", field: :code) if code.blank?

      AppSignInCode.check!(contact(account)&.value.to_s, code, purpose: :confirm, account:)
    end

    # { challenge, expires_in } for the phone's key; 422 biometric_off when it is not on for the phone.
    def challenge(device_id:)
      phone = on_phone!(device_id)
      { challenge: phone.challenge!, expires_in: BiometricKey::CHALLENGE_TTL.to_i }
    end

    # Signs in when the signature over the challenge verifies (R7: the app falls back to the password or a code).
    # Returns [token, jwt].
    def sign_in(device:, challenge:, signature:)
      phone = on_phone!(device.id)
      unless phone.signed?(challenge, signature)
        raise ApplicationService::Error.new("Face ID did not work. Log in with your password or a code", code: "biometric_failed")
      end

      IssueToken.call(account: phone.app_account, method: :biometric, device:)
    end

    def on_phone!(device_id)
      phone = device_id.present? && AppPhone.with_biometric.find_by(device_digest: AppPhone.digest(device_id))
      phone or raise ApplicationService::Error.new(NOT_ON, code: "biometric_off")
    end
  end
end
