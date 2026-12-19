# A new Convoy Driver app sign-in: JWT (scope driver_account) and its allowlist row, on the phone it came from
# (remembered, so it is no longer a new device). Other phones stay signed in (Logged-in Devices). The account keeps the
# region of its latest sign-in. A sign-in cancels a scheduled account deletion. A driver working for one company gets it picked straight away. Returns [token, driver_jwt].
module DriverApp
  class IssueToken < ApplicationService
    def initialize(account:, method:, device:)
      @account = account
      @method = method
      @device = device
    end

    def call
      DriverApp.not_suspended!(@account)
      DriverJwt.transaction do
        phone = DriverPhone.remember!(@account, @device.id, name: @device.name, platform: @device.platform, country: @device.country)
        token, payload = Warden::JWTAuth::UserEncoder.new.call(@account, :driver_account, nil)
        jwt = @account.jwts.create!(jti: payload["jti"], aud: payload["aud"], exp: Time.zone.at(payload["exp"]), driver_phone: phone,
                                    name: @device.name.to_s.strip.truncate(100).presence, sign_in_method: @method,
                                    country: @device.country, last_used_at: Time.current)
        active = @account.memberships.select(&:active?)
        PickMembership.call(jwt:, member: active.first) if active.one?
        # Signing in cancels a scheduled deletion (the session answer says so).
        jwt.deletion_cancelled = @account.deletion_scheduled?
        @account.assign_attributes(deletion_requested_at: nil)
        @account.country = @device.country
        @account.save! if @account.changed?
        @account.update_column(:last_sign_in_at, Time.current) # rubocop:disable Rails/SkipsModelValidations
        [ token, jwt ]
      end
    end
  end
end
