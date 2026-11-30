# Staff Access › Remove (any status): the row is deleted (the audit keeps it). A Live domain's staff lose the shuttles
# in the Convoy App at once (EndLinks). Allowed with Corporate Shuttle off too, so a company can always stop showing them.
module StaffAccess
  class Remove < ApplicationService
    def initialize(row:)
      @row = row
    end

    def call
      ClientEmailDomain.transaction do
        @row.lock!
        was_live = @row.live?
        @row.destroy!
        EndLinks.call(client: @row.client, domain: @row.domain) if was_live
      end
    end
  end
end
