# Which tagline audiences a signed-in person belongs to (V5-G1): parent = a Family with a child; corporate = an accepted staff
# shuttle link of a company; school_staff = an accepted link of a school (its client has a School Bus school, or a site marked
# as a school). Nobody matching = general. The app draws from these audiences + a few general lines; kids mode is the phone's.
module ConvoyApp
  class SplashAudiences < ApplicationService
    ORDER = %w[parent corporate school_staff].freeze

    def initialize(account:)
      @account = account
    end

    def call
      found = []
      found << "parent" if parent?
      employers = Shuttles.employers(@account)
      school, company = employers.partition { school?(it) }
      found << "corporate" if company.any?
      found << "school_staff" if school.any?
      found.presence || [ "general" ]
    end

    private

    def parent?
      HouseholdMember.active.joins(:household).merge(Household.kept)
                     .where(app_account_id: @account.id)
                     .where(Dependant.kept.where("dependants.household_id = households.id").arel.exists).exists?
    end

    def school?(employer)
      ActsAsTenant.with_tenant(employer.company) do
        employer.client.school.present? || ClientSite.where(client_id: employer.client.id).where.not(school_id: nil).exists?
      end
    end
  end
end
