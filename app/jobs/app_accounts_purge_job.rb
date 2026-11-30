# Daily: removes Convoy App accounts 30 days after Delete Account (the person did not sign in again), and abandoned ones
# (no phone signed in and no mobile / email left, or Create Your Account never finished). Company records (riders, bills,
# bookings) stay with the companies. A Family left with no adult is discarded. Company Leads the person was named on
# (Request Access, Suggest Convoy) keep the domain and company but lose the name and email.
class AppAccountsPurgeJob < ApplicationJob
  queue_as :default

  def perform
    purge(AppAccount.due_for_deletion)
    purge(AppAccount.abandoned)
    discard_empty_households
  end

  private

  # A Family whose last adult was removed with their account: nobody can open it any more.
  def discard_empty_households
    Household.kept.where.not(id: HouseholdMember.active.select(:household_id)).find_each do |household|
      household.with_lock do
        next if household.members.active.exists?

        ConvoyApp::Households::Delete.discard!(household)
      end
    end
  end

  def unname_leads(account)
    emails = account.identities.select(&:email?).map(&:value)
    leads = CompanyLead.where(id: AccessRequest.where(app_account_id: account.id).select(:company_lead_id)).or(CompanyLead.where(named_via: emails))
    leads.update_all(named_name: nil, named_via: nil) # rubocop:disable Rails/SkipsModelValidations
  end

  # Re-checks each one under its lock: someone who signs in while the job runs is kept.
  def purge(scope)
    scope.find_each do |account|
      account.with_lock do
        next unless scope.exists?(account.id)

        unname_leads(account)
        account.destroy!
      end
    end
  end
end
