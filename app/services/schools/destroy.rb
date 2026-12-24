# Delete School (FE API-ISSUES #53): a school added by mistake (or a test school from Set Up School Bus) is removed with
# its setup (years, levels, fares, policy, wizard, labels...) and its row in Convoy's school directory when nobody uses it.
# Refused while it has real data: riders, plans, bills...
module Schools
  class Destroy < ApplicationService
    USES = {
      riders: [ "riders", ->(s) { s.riders } ],
      rider_datasets: [ "rider data uploads", ->(s) { s.rider_datasets } ],
      families: [ "families", ->(s) { s.families } ],
      bus_requests: [ "bus requests", ->(s) { s.bus_requests } ],
      plans: [ "route plans", ->(s) { s.plans } ],
      school_stops: [ "stops", ->(s) { s.school_stops } ],
      own_stops: [ "Stop Library stops of its own", ->(s) { Stop.where(owner_school_id: s.id) } ],
      bills: [ "family bills", ->(s) { s.school_bills } ],
      payouts: [ "pay runs", ->(s) { s.school_payouts } ],
      documents: [ "finance documents", ->(s) { s.school_documents } ],
      cca_bookings: [ "CCA rides", ->(s) { s.cca_bookings } ],
      feasibility_studies: [ "feasibility studies", ->(s) { FeasibilityStudy.where(school_id: s.id) } ],
      client_sites: [ "client sites", ->(s) { ClientSite.where(school_id: s.id) } ],
      notices: [ "notices", ->(s) { Notice.where(school_id: s.id) } ]
    }.freeze

    def initialize(school)
      @school = school
    end

    def call
      uses = USES.filter_map { |key, (label, rel)| [ key, label ] if rel.call(@school).exists? }
      if uses.any?
        raise Error.new("#{@school.name} has #{uses.map(&:last).to_sentence}, so it cannot be deleted. Use Hide This to hide its setup instead",
                        code: :in_use, details: { uses: uses.map(&:first) })
      end

      School.transaction do
        # Routing runs of deleted (discarded) plans; the table has no association on School.
        RoutingRun.where(school_id: @school.id).delete_all
        @school.destroy!
        unlist
      end
    end

    private

    # The directory row this school added (School#list_in_directory) leaves the parents' search unless a child is on it or
    # another company runs a school of that name.
    def unlist
      row = DirectorySchool.kept.find_by(name_key: DirectorySchool.key_of(@school.name), source: "company") or return
      return if row.dependants.exists?
      return if ActsAsTenant.without_tenant { School.pluck(:name).any? { DirectorySchool.key_of(it) == row.name_key } }

      row.discard!
    end
  end
end
