# Driver app passwords (V2 Account Security).
# - Forgot Password (signed out): send_code(email) → verify(email, code) gives a reset token (15 minutes, once) →
#   reset(token, password): every phone is logged out and loses its biometric key; the driver logs in again.
#   Unknown emails get the same answer and no email, so nobody can find out which emails have accounts.
# - Change Password (signed in): the current password, then the new one; other phones are logged out.
module DriverApp
  module Passwords
    module_function

    def verifier = Rails.application.message_verifier(:driver_reset_password)

    # Answer { email, expires_in (+ dev_code when sent) }.
    def send_code(email:, ip: nil)
      email = DriverAccount.normalize_value_for(:email, email)
      raise ApplicationService::Error.new("Enter your email", field_code: "required", field: :email, details: { email: [ "can't be blank" ] }) if email.blank?

      account = DriverAccount.find_by(email:)
      code = nil
      if account
        _record, code = DriverCode.issue!(purpose: :reset_password, target: email, account:, ip:)
        DriverMailer.code(email, code, "reset_password").deliver_later
      end
      { email:, expires_in: DriverCode::TTL.to_i, **DriverApp.dev_code(code) }
    end

    # The emailed code → { reset_token, expires_in }.
    def verify(email:, code:)
      email = DriverAccount.normalize_value_for(:email, email)
      record = DriverCode.verify!(purpose: :reset_password, target: email.to_s, code:)
      account = record.driver_account
      raise ApplicationService::Error.new("That code has expired. Ask for a new code", code: "expired", field: :code) unless account&.email == email

      { reset_token: verifier.generate({ "a" => account.id, "fp" => fingerprint(account) }, expires_in: 15.minutes),
        expires_in: 15.minutes.to_i }
    end

    # Sets the new password (the code proved the email, so it counts as verified). Returns the account.
    def reset(token:, password:, password_confirmation: nil)
      data = verifier.verified(token.to_s)
      account = data && DriverAccount.find_by(id: data["a"])
      unless account && ActiveSupport::SecurityUtils.secure_compare(data["fp"].to_s, fingerprint(account))
        raise ApplicationService::Error.new("This reset has expired. Ask for a new code", code: "reset_expired")
      end

      account.transaction do
        save!(account, password, password_confirmation)
        account.update!(email_verified_at: account.email_verified_at || Time.current)
        SignOutOthers.call(account:)
      end
      account
    end

    # Change Password: needs the current password. Other phones are logged out. Returns how many.
    def change(jwt:, current_password:, password:, password_confirmation: nil)
      account = jwt.driver_account
      raise ApplicationService::Error.new("Add an email and a password to your account first, then you can change the password here", code: "password_needed") unless account.password_set?
      unless account.valid_password?(current_password.to_s)
        raise ApplicationService::Error.new("Your current password is not right. Check it and enter it again", code: "wrong_password", field: :current_password, details: { current_password: [ "is not right" ] })
      end

      account.transaction do
        save!(account, password, password_confirmation)
        SignOutOthers.call(account:, keep: jwt)
      end
    end

    def save!(account, password, confirmation)
      raise ApplicationService::Error.new("Enter a new password", field_code: "required", field: :password, details: { password: [ "can't be blank" ] }) if password.blank?

      account.update!(password:, password_confirmation: confirmation || password, password_set_at: Time.current)
    end

    # Changes with the password, so a reset token works once.
    def fingerprint(account) = Digest::SHA256.hexdigest("#{account.id}:#{account.encrypted_password}")[0, 16]
  end
end
