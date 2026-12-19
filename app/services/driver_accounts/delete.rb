# Convoy Admin > Sign-ups > Delete account (Q4): removed at once, no 30-day grace. As with Delete Account in the app the
# person leaves every company first (active → Past Drivers, pending → declined) and is signed out everywhere; then
# PurgeAccount removes the profile, licences and photos. Companies keep their records and trip history under the name.
module DriverAccounts
  module Delete
    module_function

    def call(account:)
      account.transaction do
        DriverApp::DeleteAccount.disconnect_everywhere(account)
        DriverApp::SignOutOthers.call(account:)
        DriverApp::PurgeAccount.call(account:)
      end
    end
  end
end
