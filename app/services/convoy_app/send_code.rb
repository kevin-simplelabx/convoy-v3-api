# Log In, Mobile tab, step 1: a one-time code for the mobile of an account (recorded; not sent until SMS goes out). Log In
# never creates an account: a mobile no account has answers no_account before any code ("No account with … yet").
# Returns { kind, value, display, expires_in }.
module ConvoyApp
  class SendCode < ApplicationService
    def initialize(mobile:, ip: nil)
      @target = Target.call(kind: "mobile", value: mobile)
      @ip = ip
    end

    def call
      identity = AppIdentity.find_by(kind: "mobile", value: @target.value) or ConvoyApp.no_account!(@target.display)
      AppSignInCode.issue!(@target.value, purpose: :login, account: identity.app_account, ip: @ip)
      { **@target.to_h, expires_in: AppSignInCode::TTL.to_i }
    end
  end
end
