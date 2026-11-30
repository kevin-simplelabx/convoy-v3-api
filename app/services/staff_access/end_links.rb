# A domain stopped being Live for a client (removed): the client's staff shuttle links made by a work email at that
# domain end. Accepted ones become "ended" (hidden in the app at once; ConvoyApp::Links::Match invites them again if the
# domain is Live again); invitations not answered yet are dropped; declined (Not Me) and removed rows stay as they are.
# A person who also has a verified (not paused) work email on another Live domain of the same client keeps the link (or
# invitation): it moves to that email. Called after the row left "live".
module StaffAccess
  class EndLinks < ApplicationService
    def initialize(client:, domain:)
      @client = client
      @domain = domain
    end

    def call
      ActsAsTenant.with_tenant(@client.company) do
        riders = @client.riders.where(status: %w[invited accepted]).where("matched_email LIKE ?", "%@#{ClientRider.sanitize_sql_like(@domain)}")
        live = ClientEmailDomain.live.where(client_id: @client.id).pluck(:domain)
        riders.includes(app_account: :identities).find_each do |rider|
          other = live.any? && rider.app_account.identities.find { it.email? && it.work? && !it.links_paused? && live.include?(it.domain) }
          if other then rider.update!(matched_email: other.value)
          elsif rider.invited? then rider.destroy!
          else rider.update!(status: "ended")
          end
        end
      end
    end
  end
end
