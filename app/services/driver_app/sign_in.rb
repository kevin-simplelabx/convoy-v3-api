# Sign in, step 2: the mobile and its one-time code. The first correct code creates the account (Create an Account);
# company records with that mobile become the person's memberships. Then Admit: the session, or the new-device email
# step.
module DriverApp
  class SignIn < ApplicationService
    def initialize(phone:, code:, device:, ip: nil)
      @phone = DriverApp.phone!(phone)
      @code = code
      @device = device
      @ip = ip
    end

    def call
      DriverCode.verify!(purpose: :sign_in, target: @phone, code: @code)

      new_account = !DriverAccount.exists?(phone: @phone)
      account = DriverAccount.for_phone!(@phone)
      account.update!(phone_verified_at: account.phone_verified_at || Time.current)
      account.link_memberships!
      ShareProfile.call(account:)
      Admit.call(account:, method: :code, device: @device, trusted: new_account, ip: @ip)
    end
  end
end
