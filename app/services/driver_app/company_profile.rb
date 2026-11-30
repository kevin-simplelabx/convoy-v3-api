# Company Profile in the Driver app (View Company Profile on a request, Employment History, Transport Company): what
# the company shows publicly and the driver's own metrics with it. Metrics start once the driver connects; they sum the
# driver's records at this company (a driver who left and came back has two). Returns a hash for DriverCompanyProfileBlueprint.
module DriverApp
  class CompanyProfile < ApplicationService
    def initialize(account:, member:)
      @account = account
      @member = member
    end

    def call
      company = @member.company
      mine = @account.memberships.select { it.company_id == company.id }
      joined = mine.select { it.active? || it.past? }
      { member: @member, company:, connected: joined.any?(&:active?), metrics: joined.empty? ? nil : metrics(joined) }
    end

    private

    def metrics(joined)
      per = DriverApp::Metrics.call(members: joined).values
      active = joined.any?(&:active?)
      {
        from: joined.filter_map(&:joined_at).min&.to_date,
        to: active ? nil : joined.filter_map(&:left_at).max&.to_date,
        total_trips: per.sum { it[:trips] },
        hours_driven: per.sum { it[:hours] }.round(1),
        distance_km: per.sum { it[:km] }.round(1),
        avg_rating: nil # ratings do not exist yet: the app shows "-"
      }
    end
  end
end
