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
        raise Error.new("This domain is not confirmed by the client yet, so it cannot be #{@approve ? 'approved' : 'declined'}. Wait for the client to confirm it", code: "not_confirmed") unless @row.confirmed?

        @row.update!(status: @approve ? "live" : "declined", decided_at: Time.current, decided_by: @actor, decided_by_name: @actor.name,
                     reason: @approve ? nil : ClientEmailDomain::DECLINED_BY_CONVOY)
      end
      @row
    end
  end
end
