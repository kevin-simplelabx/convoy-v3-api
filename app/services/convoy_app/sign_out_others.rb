# Every sign-in of the account but keep ends (their push tokens go with them), and the other phones lose Face ID (they log
# in again with a code or password). Used by Change Password (keep = this sign-in) and Forgot Password (keep nil: every
# phone). Returns how many sign-ins ended.
module ConvoyApp
  class SignOutOthers < ApplicationService
    def initialize(account:, keep: nil)
      @account = account
      @keep = keep
    end

    def call
      AppJwt.transaction do
        others = @account.jwts.where.not(id: @keep&.id).to_a
        others.each(&:destroy!)
        @account.phones.with_biometric.where.not(id: @keep&.app_phone_id).find_each(&:biometric_off!)
        others.size
      end
    end
  end
end
