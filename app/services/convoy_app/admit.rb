# After the first proof (mobile code, email password, work email code): a phone the account has not used before needs a
# second code to the account's other personal contact (NewDevice); otherwise the sign-in is made at once. trusted: skip
# the check (a new account, a password reset). via: what the person logged in with (mobile, email, work).
# Returns { signed_in: [token, jwt] } or { new_device: answer }.
module ConvoyApp
  class Admit < ApplicationService
    def initialize(account:, method:, via:, device:, trusted: false, ip: nil)
      @account = account
      @method = method
      @via = via
      @device = device
      @trusted = trusted
      @ip = ip
    end

    def call
      contact = NewDevice.contact(@account, @via) unless @trusted || AppPhone.find_for(@account, @device.id)
      if contact
        { new_device: NewDevice.start(account: @account, method: @method, contact:, device: @device, ip: @ip) }
      else
        { signed_in: IssueToken.call(account: @account, method: @method, device: @device) }
      end
    end
  end
end
