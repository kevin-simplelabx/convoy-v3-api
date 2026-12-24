# Convoy Admin > Sign-ups > Suspend / Lift Suspension (Q4). Suspend needs a reason; the driver is signed out of every
# phone at once (tokens gone, sockets closed, biometric keys off). While suspended the app refuses sign-in (403
# `suspended`) and no company can give them new work (AssignableDriverValidator); companies see account_suspended.
# Lift lets them sign in again at once. Both are audited on the account.
module DriverAccounts
  class Suspend < ApplicationService
    def initialize(account:, by:, reason: nil, lift: false)
      @account = account
      @by = by
      @reason = reason.to_s.squish
      @lift = lift
    end

    def call
      @account.with_lock { @lift ? lift : suspend }
      @account
    end

    private

    def suspend
      raise Error.new("#{label} is already suspended, so there is nothing to do. Reload the page", code: "already_suspended") if @account.suspended?
      raise Error.new("Give a reason for suspending #{label}", code: "reason_required", field: :reason, details: { reason: [ "can't be empty" ] }) if @reason.blank?

      @account.update!(suspended_at: Time.current, suspended_reason: @reason, suspended_by: @by)
      DriverApp::SignOutOthers.call(account: @account)
    end

    def lift
      raise Error.new("#{label} is not suspended, so there is nothing to lift. Reload the page", code: "not_suspended") unless @account.suspended?

      @account.update!(suspended_at: nil, suspended_reason: nil, suspended_by: nil)
    end

    def label = @account.name || @account.phone_display
  end
end
