# After the first proof (mobile code or password): a phone the account has not used before needs an email code too when
# the account has a verified email (NewDevice), otherwise the sign-in is made at once. trusted: skip the check (a brand
# new account, the new-device code just given). Returns { signed_in: [token, jwt] } or { new_device: answer }.
module DriverApp
  class Admit < ApplicationService
    def initialize(account:, method:, device:, trusted: false, ip: nil)
      @account = account
      @method = method
      @device = device
      @trusted = trusted
      @ip = ip
    end

    def call
      DriverApp.not_suspended!(@account)
      if !@trusted && NewDevice.needed?(@account, @device)
        { new_device: NewDevice.start(account: @account, method: @method, device: @device, ip: @ip) }
      else
        { signed_in: IssueToken.call(account: @account, method: @method, device: @device) }
      end
    end
  end
end
