# Finds the organisations a person's verified work emails belong to and invites them (never links without a tap):
# a work email on a **Live** Staff Access domain of a Managed Client (client_email_domains) makes a client_riders row
# (staff shuttle); a work email equal to a client user's email offers that user (teacher / booker link). Rows that exist
# (accepted, declined, removed) are left alone, so a "Not Me" or an office removal stays; an "ended" row (its domain
# stopped being Live, then is Live again) is invited again. Work emails past their re-verify date find nothing new.
# Reads across companies only to find candidates; each row is written inside its own company. A new invite is also an alert.
# direct: true (only right after the Work tab created the account, Q11): a new shuttle row is linked at once (accepted, no
# Accept card, no alert) — the client's domain is Live and the person has just proved the email. Returns those links.
module ConvoyApp
  module Links
    class Match < ApplicationService
      def initialize(account:, direct: false)
        @account = account
        @direct = direct
        @linked = []
      end

      def call
        work = @account.identities.reload.select { it.email? && it.work? && !it.links_paused? }
        return [] if work.empty?

        domains, users = candidates(work)
        companies = Company.active.where(id: (domains.map(&:company_id) + users.map(&:company_id)).uniq).index_by(&:id)
        domains.group_by(&:client).each { |client, rows| invite_rider(companies[client.company_id], client, rows, work) if companies[client.company_id] }
        users.each { |user| invite_booker(companies[user.company_id], user) if companies[user.company_id] }
        @linked
      end

      private

      def candidates(work)
        ActsAsTenant.without_tenant do
          domains = ClientEmailDomain.live.where(domain: work.map(&:domain)).where(client_id: Client.kept.managed.company.select(:id)).includes(:client).to_a
          users = ClientUser.kept.where(email: work.map(&:value), app_account_id: nil).where(client_id: Client.kept.select(:id)).to_a
          [ domains, users ]
        end
      end

      def invite_rider(company, client, rows, work)
        email = work.find { |w| rows.any? { it.domain == w.domain } }.value
        ActsAsTenant.with_tenant(company) do
          rider = ClientRider.create_or_find_by!(client_id: client.id, app_account_id: @account.id) do |r|
            r.matched_email = email
            r.assign_attributes(status: "accepted", responded_at: Time.current) if @direct
          end
          if rider.previously_new_record? && rider.accepted?
            @linked << { id: rider.id, organisation: client.name, company: company.name }
          elsif rider.previously_new_record?
            Alerts.safely { Alerts::Invites.employer(rider, client) }
          elsif reinvite(rider, email)
            Alerts.safely { Alerts::Invites.employer(rider, client, again: true) }
          end
        end
      end

      def reinvite(rider, email)
        rider.with_lock do
          next false unless rider.ended?

          rider.update!(status: "invited", matched_email: email, responded_at: nil, removed_by: nil)
        end
      end

      def invite_booker(company, user)
        ActsAsTenant.with_tenant(company) do
          user.with_lock do
            next if user.app_account_id

            user.update!(app_account_id: @account.id, app_link_status: "invited", app_matched_email: user.email)
            Alerts.safely { Alerts::Invites.bookings(user) }
          end
        end
      end
    end
  end
end
