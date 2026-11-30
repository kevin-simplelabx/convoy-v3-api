# Log In, Mobile tab, step 2: the mobile and its code, then Admit (the session, or the new-phone code to the personal
# email). Returns { signed_in: [token, jwt] } or { new_device: answer }.
module ConvoyApp
  class SignIn < ApplicationService
    def initialize(mobile:, code:, device:, ip: nil)
      @target = Target.call(kind: "mobile", value: mobile)
      @code = code
      @device = device
      @ip = ip
    end

    def call
      identity = AppIdentity.find_by(kind: "mobile", value: @target.value) or ConvoyApp.no_account!(@target.display)
      account = identity.app_account
      AppSignInCode.check!(@target.value, @code, purpose: :login, account:)
      Admit.call(account:, method: :code, via: "mobile", device: @device, ip: @ip)
    end
  end
end
