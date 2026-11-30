# Convoy Admin › Staff Access Requests: Approve (→ Live: staff with that domain are invited the next time the Convoy App
# matches their work email) or Decline (fixed reason). Only rows the client's contact confirmed.
module StaffAccess
  class Decide < ApplicationService
    def initialize(row:, approve:, actor:)
      @row = row
      @approve = approve
      @actor = actor
    end

    def call
      @row.with_lock do
        raise Error, "Only a domain the client confirmed can be #{@approve ? 'approved' : 'declined'}" unless @row.confirmed?

        @row.update!(status: @approve ? "live" : "declined", decided_at: Time.current, decided_by: @actor, decided_by_name: @actor.name,
                     reason: @approve ? nil : ClientEmailDomain::DECLINED_BY_CONVOY)
      end
      @row
    end
  end
end
