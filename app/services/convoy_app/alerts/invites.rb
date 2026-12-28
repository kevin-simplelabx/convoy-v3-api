# Invitation alerts (tap opens Organisations or the Family invites on Home): an employer added the person to its staff
# shuttle, a school / company linked their work email to its bookings, an adult invited them into a Family.
module ConvoyApp
  module Alerts
    module Invites
      module_function

      # again: invited again after its domain was Live again (StaffAccess::EndLinks), so a new alert (own key).
      def employer(rider, client, again: false)
        key = again ? "invite:shuttle:#{rider.id}:#{rider.updated_at.to_i}" : "invite:shuttle:#{rider.id}"
        Alerts.write([ { app_account_id: rider.app_account_id, kind: "invite_employer", text_key: "invite_employer",
                         params: { client: client.name, email: rider.matched_email }, company_id: rider.company_id, target: "organisations",
                         target_id: rider.id, dedupe_key: key } ])
      end

      def bookings(user)
        Alerts.write([ { app_account_id: user.app_account_id, kind: "invite_bookings", text_key: "invite_bookings",
                         params: { client: user.client.name, email: user.app_matched_email }, company_id: user.company_id, target: "organisations",
                         target_id: user.id, dedupe_key: "invite:bookings:#{user.id}" } ])
      end

      def family(member, by:)
        Alerts.write([ { app_account_id: member.app_account_id, kind: "invite_family", text_key: "invite_family",
                         params: { by: by.display_name, family: member.household.name }, target: "household_invitations",
                         target_id: member.id, dedupe_key: "invite:family:#{member.id}:#{member.updated_at.to_i}" } ])
      end
    end
  end
end
