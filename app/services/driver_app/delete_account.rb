# Account Security › Delete Account. A code to the mobile confirms it; then the driver is disconnected from every company at
# once (accepted ones leave, pending invitations are declined), signed out everywhere (all phones forgotten, biometric
# keys gone) and the account is scheduled for deletion. Signing in within DriverAccount::DELETION_GRACE cancels it
# (IssueToken); after that DriverAccountsPurgeJob removes the profile, licences and photos (PurgeAccount). The companies
# keep their trip records. A company has to send a new request after a cancelled deletion.
module DriverApp
  module DeleteAccount
    module_function

    # The code to the account's mobile. Answer { phone_display, expires_in }.
    def send_code(account:, ip: nil)
      DriverCode.issue!(purpose: :delete_account, target: account.phone, account:, ip:)
      { phone_display: account.phone_display, expires_in: DriverCode::TTL.to_i }
    end

    # Returns the account (deletion_requested_at set).
    def schedule(account:, code:)
      DriverCode.verify!(purpose: :delete_account, target: account.phone, code:)
      account.transaction do
        disconnect_everywhere(account)
        SignOutOthers.call(account:)
        account.phones.delete_all
        account.update!(deletion_requested_at: Time.current)
      end
      account
    end

    def disconnect_everywhere(account)
      account.memberships.each do |member|
        action = if member.active? then "remove" elsif member.pending? then "decline" end
        next unless action

        ActsAsTenant.with_tenant(member.company) { Drivers::Act.call(driver: member, action:, user: nil, company: member.company) }
      end
    end
  end
end
