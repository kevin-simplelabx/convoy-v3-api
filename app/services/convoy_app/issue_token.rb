# A new Convoy App sign-in: JWT (scope app_account) and its allowlist row, on the phone it came from (remembered, so it
# is no longer a new phone). Other phones stay signed in. A sign-in cancels Delete Account. method: code, password or
# biometric. Returns [token, app_jwt].
module ConvoyApp
  class IssueToken < ApplicationService
    def initialize(account:, method:, device:)
      @account = account
      @method = method
      @device = device
    end

    def call
      AppJwt.transaction do
        phone = AppPhone.remember!(@account, @device)
        token, payload = Warden::JWTAuth::UserEncoder.new.call(@account, :app_account, nil)
        jwt = @account.jwts.create!(jti: payload["jti"], aud: payload["aud"], exp: Time.zone.at(payload["exp"]), app_phone: phone,
                                    name: @device.name.to_s.strip.truncate(100).presence, sign_in_method: @method,
                                    last_used_at: Time.current)
        @account.update!(delete_requested_at: nil) if @account.delete_requested_at
        @account.update_column(:last_sign_in_at, Time.current) # rubocop:disable Rails/SkipsModelValidations
        [ token, jwt ]
      end
    end
  end
end
