# Convoy App passwords (V2 Create Account / Log In / Account Details). A password goes with the personal email (Email tab
# log-in); work emails never get one. Rules: 8+ characters, a letter and a number (AppAccount::PASSWORD_RULES).
# - Forgot Password (signed out): send_code(email) → verify(email, code) gives a reset token (15 minutes, once) →
#   reset(token, password, device): every other phone is signed out and loses Face ID; this phone is signed in at once
#   ("Save and Log In"), with no new-phone code (R5). An unknown email answers no_account, a work email work_email.
# - Set (signed in, none yet): needs a personal email. Change: needs the current password; other phones are signed out.
module ConvoyApp
  module Passwords
    module_function

    RESET_TTL = 15.minutes

    def verifier = Rails.application.message_verifier(:app_reset_password)

    # Returns { kind, value, display, expires_in }.
    def send_code(email:, ip: nil)
      identity = personal_email!(email)
      AppSignInCode.issue!(identity.value, purpose: :reset, account: identity.app_account, ip:)
      { kind: "email", value: identity.value, display: identity.display, expires_in: AppSignInCode::TTL.to_i }
    end

    # The code → { reset_token, expires_in }.
    def verify(email:, code:)
      identity = personal_email!(email)
      account = identity.app_account
      AppSignInCode.check!(identity.value, code, purpose: :reset, account:)
      { reset_token: verifier.generate({ "a" => account.id, "fp" => fingerprint(account) }, expires_in: RESET_TTL),
        expires_in: RESET_TTL.to_i }
    end

    # Sets the new password and signs this phone in. Returns [token, jwt].
    def reset(token:, password:, device:, password_confirmation: nil)
      data = verifier.verified(token.to_s)
      account = data && AppAccount.find_by(id: data["a"])
      unless account && ActiveSupport::SecurityUtils.secure_compare(data["fp"].to_s, fingerprint(account))
        raise ApplicationService::Error.new("This reset has expired. Ask for a new code", code: "reset_expired", field: :reset_token)
      end

      AppAccount.transaction do
        account.lock!
        save!(account, password, password_confirmation)
        SignOutOthers.call(account:)
        IssueToken.call(account:, method: :code, device:)
      end
    end

    # Set or Change Password on the Log-in card. Returns { password_set: true, signed_out } (other sign-ins ended).
    def update(jwt:, password:, password_confirmation: nil, current_password: nil)
      account = jwt.app_account
      AppAccount.transaction do
        account.lock!
        if account.password_set?
          unless account.valid_password?(current_password.to_s)
            raise ApplicationService::Error.new("Current password is wrong. Check it and try again", code: "wrong_password", field: :current_password,
                                                details: { current_password: [ "is wrong" ] })
          end
        elsif account.personal_email.nil?
          raise ApplicationService::Error.new("Add a personal email first, then set a password", code: "email_needed", field: :password)
        end

        changed = account.password_set?
        save!(account, password, password_confirmation)
        { password_set: true, signed_out: changed ? SignOutOthers.call(account:, keep: jwt) : 0 }
      end
    end

    # 422 "Set a password that meets every rule" (what is missing in details) unless the password follows the rules and
    # matches its confirmation (none sent = not checked).
    def check!(password, confirmation = nil)
      raise ApplicationService::Error.new("Enter a password", field_code: "required", field: :password, details: { password: [ "can't be blank" ] }) if password.blank?

      probe = AppAccount.new(password:, password_confirmation: confirmation || password)
      probe.validate
      details = probe.errors.to_hash.slice(:password, :password_confirmation)
      if details.any?
        fields = details.flat_map { |name, texts| texts.map { |text| { field: name.to_s, code: name == :password_confirmation ? "does_not_match" : "invalid", message: "#{name == :password ? 'Your password' : 'The confirmation'} #{text}" } } }
        raise ApplicationService::Error.new("Set a password that meets every rule", details:, fields:)
      end
    end

    def save!(account, password, confirmation)
      check!(password, confirmation)
      account.update!(password:, password_confirmation: confirmation || password, password_set_at: Time.current)
    end

    # The personal email of an account for Forgot Password: no_account / work_email otherwise (R3).
    def personal_email!(email)
      target = Target.call(kind: "email", value: email)
      identity = AppIdentity.find_by(kind: "email", value: target.value)
      raise ApplicationService::Error.new("There is no account with #{target.display}. Check for a typo", code: "no_account", field: :email) unless identity
      raise ApplicationService::Error.new("This is a work email. Use the Work tab to log in", code: "work_email", field: :email) if identity.work?

      identity
    end

    # Changes with the password, so a reset token works once.
    def fingerprint(account) = Digest::SHA256.hexdigest("#{account.id}:#{account.encrypted_password}")[0, 16]
  end
end
