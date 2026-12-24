# Biometric log-in (Fingerprint, Face ID, Face Unlock): the phone keeps a private key unlocked by its biometrics; the
# server keeps the public key on the phone's row (DriverPhone) and logs in whoever signs a fresh challenge with it.
# - turn_on: right after a code or password sign-in (DriverJwt#fresh?), or with a "Confirm it's you" SMS code (send_code)
#   when turned on later from Settings. One key per phone: another account's key on the same phone ends.
# - turn_off: this phone. Other ends: Log Out of All Other Devices, password change / reset, account deletion.
# - challenge(device_id) → sign_in(device_id, challenge, signature): the phone is already known, so no new-device code.
module DriverApp
  module Biometric
    module_function

    NOT_ON = "Biometric log-in is not on for this phone yet. Log in with your phone number; you can turn it on after".freeze

    def send_code(jwt:, ip: nil)
      account = jwt.driver_account
      DriverCode.issue!(purpose: :confirm, target: account.phone, account:, ip:)
      { phone_display: account.phone_display, expires_in: DriverCode::TTL.to_i }
    end

    def turn_on(jwt:, public_key:, code: nil)
      phone = jwt.driver_phone or raise ApplicationService::Error.new("Log in again on this phone first, then turn on biometric log-in", code: "log_in_again")
      unless jwt.fresh?
        raise ApplicationService::Error.new("Confirm it's you first. Enter the code we sent to your phone", code: "confirm_needed", field: :code) if code.blank?

        DriverCode.verify!(purpose: :confirm, target: jwt.driver_account.phone, code:)
      end
      unless DriverPhone.public_key(public_key)
        raise ApplicationService::Error.new("This phone's biometric key cannot be used. Update the app and try again", code: "invalid", field: :public_key, details: { public_key: [ "is not an EC P-256 public key" ] })
      end

      DriverPhone.transaction do
        DriverPhone.with_biometric.where(device_digest: phone.device_digest).where.not(id: phone.id).find_each(&:biometric_off!)
        phone.biometric_on!(public_key)
      end
      phone
    end

    def turn_off(jwt:) = jwt.driver_phone&.biometric_off!

    # { challenge, expires_in } for the phone's key; 422 when biometric log-in is not on for it.
    def challenge(device_id:)
      phone = on_phone!(device_id)
      { challenge: phone.challenge!, expires_in: DriverPhone::CHALLENGE_TTL.to_i }
    end

    # Signs in when the signature over the challenge verifies. Returns [token, jwt].
    def sign_in(device:, challenge:, signature:)
      phone = on_phone!(device.id)
      raise ApplicationService::Error.new("Biometric log-in failed. Log in with your phone number", code: "biometric_failed") unless phone.signed?(challenge, signature)

      IssueToken.call(account: phone.driver_account, method: :biometric, device:)
    end

    def on_phone!(device_id)
      phone = device_id.present? && DriverPhone.with_biometric.find_by(device_digest: DriverPhone.digest(device_id))
      phone or raise ApplicationService::Error.new(NOT_ON, code: "biometric_off")
    end
  end
end
