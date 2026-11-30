# Log Out of All Other Devices (also after a password change): every other sign-in of the account ends, and the other
# phones lose their biometric log-in key (they log in again with a code). keep: the sign-in that stays (nil = none, as
# after a password reset). Returns how many sign-ins ended.
module DriverApp
  class SignOutOthers < ApplicationService
    def initialize(account:, keep: nil)
      @account = account
      @keep = keep
    end

    def call
      DriverJwt.transaction do
        others = @account.jwts.where.not(id: @keep&.id).to_a
        others.each { SignOut.call(jwt: it) }
        @account.phones.with_biometric.where.not(id: @keep&.driver_phone_id).find_each(&:biometric_off!)
        others.size
      end
    end
  end
end
