# Removes a driver's account for good, 30 days after Delete Account: the profile, licences (and their card photos), photo,
# codes and phones go, and so do the audit rows that kept their personal details. The company records stay (their
# driver_account_id is cleared), so trip records, pay and history remain with the companies.
module DriverApp
  class PurgeAccount < ApplicationService
    def initialize(account:)
      @account = account
    end

    def call
      Audited::Audit.transaction do
        ActsAsTenant.without_tenant { @account.destroy! } # clears driver_account_id on every company's record
        Audited::Audit.where(auditable_type: "DriverAccount", auditable_id: @account.id)
                      .or(Audited::Audit.where(associated_type: "DriverAccount", associated_id: @account.id)).delete_all
      end
    end
  end
end
