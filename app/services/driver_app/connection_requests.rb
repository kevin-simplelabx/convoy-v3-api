# Connection requests on the Driver app's bell: an invitation from a company (Drivers::Invite / resend / reinvite) is a
# `connection_request` line on the pending record. It stays on the bell: Important while it waits, Recent once answered
# (the line's text becomes the outcome). A request not answered within InvitedDriver::REQUEST_HOURS is declined by
# `expire_due!` (ConnectionRequestsExpireJob, every 5 minutes); the company sees it as Expired.
module DriverApp
  module ConnectionRequests
    module_function

    # The company sent (or resent) a request: one fresh line, replacing the old one of this record.
    def sent(member)
      ActsAsTenant.with_tenant(member.company) do
        DriverNotification.where(DriverNotification.member_key(member)).where(kind: "connection_request").delete_all
        who = member.requested_by&.shown_name
        DriverNotification.create!(DriverNotification.member_key(member).merge(
          company_id: member.company_id, kind: "connection_request", title: "Connection request",
          body: "#{who ? "#{who} from " : ''}#{member.company.name} wants to connect with you as a driver."
        ))
      end
    end

    # The driver answered (accept / decline), or the clock did (expired): the line says what happened and is read.
    def answered(member, outcome)
      company = member.company.name
      body = {
        accepted: "You accepted. You are now connected as a driver for #{company}. Your trips will show on Drive once they assign you.",
        declined: "You declined this request.",
        expired: "This request was automatically declined after #{InvitedDriver::REQUEST_HOURS} hours without response."
      }.fetch(outcome)
      ActsAsTenant.with_tenant(member.company) do
        DriverNotification.where(DriverNotification.member_key(member)).where(kind: "connection_request")
                          .update_all(body:, read_at: Time.current, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      end
      Realtime.notifications_changed([ DriverNotification.member_key(member) ])
    end

    # Declines every request past its 48 hours; returns how many.
    def expire_due!(now: Time.current)
      count = 0
      ActsAsTenant.without_tenant do
        [ Driver, OperatorDriver ].each do |klass|
          klass.request_due(now).includes(:company).find_each do |member|
            member.with_lock do
              next unless member.pending?

              member.expire!
              answered(member, :expired)
              count += 1
            end
          end
        end
      end
      count
    end
  end
end
