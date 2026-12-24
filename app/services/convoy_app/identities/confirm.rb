# "Confirm it is you" before Change Mobile / Change Personal Email (A4): Face ID on this phone (a signed challenge), else
# the password, else a code to the contact being changed (R7: the app falls back in that order). Gives a confirm token
# (10 minutes, this identity only, void once the password or that contact changes) that the change's code and verify
# steps send back (Check).
module ConvoyApp
  module Identities
    module Confirm
      module_function

      TTL = 10.minutes
      NEEDED = "Confirm it is you first".freeze

      def verifier = Rails.application.message_verifier(:app_confirm_identity)

      # The code to the current contact. Returns { sent_to { kind, display }, expires_in }.
      def send_code(account:, identity:, ip: nil)
        AppSignInCode.issue!(identity.value, purpose: :confirm, account:, ip:)
        { sent_to: { kind: identity.kind, display: identity.display }, expires_in: AppSignInCode::TTL.to_i }
      end

      # Returns { confirm_token, expires_in }.
      def call(jwt:, identity:, password: nil, code: nil, challenge: nil, signature: nil)
        account = jwt.app_account
        if challenge.present?
          unless jwt.app_phone&.signed?(challenge, signature)
            raise ApplicationService::Error.new("Face ID did not work. Use your password or a code", code: "biometric_failed")
          end
        elsif password.present?
          unless account.password_set? && account.valid_password?(password.to_s)
            raise ApplicationService::Error.new("Wrong password. Check it and try again", code: "wrong_password", field: :password, details: { password: [ "is wrong" ] })
          end
        elsif code.present?
          AppSignInCode.check!(identity.value, code, purpose: :confirm, account:)
        else
          raise ApplicationService::Error.new(NEEDED, code: "confirm_needed")
        end
        { confirm_token: verifier.generate({ "a" => account.id, "i" => identity.id, "fp" => fingerprint(account, identity) }, expires_in: TTL),
          expires_in: TTL.to_i }
      end

      # 422 confirm_needed unless the token confirms this identity of this account.
      def check!(account:, identity:, token:)
        data = token.present? && verifier.verified(token.to_s)
        return if data && data["a"] == account.id && data["i"] == identity.id &&
                  ActiveSupport::SecurityUtils.secure_compare(data["fp"].to_s, fingerprint(account, identity))

        raise ApplicationService::Error.new(NEEDED, code: "confirm_needed")
      end

      def fingerprint(account, identity) = Digest::SHA256.hexdigest("#{account.id}:#{identity.value}:#{account.encrypted_password}")[0, 16]
    end
  end
end
