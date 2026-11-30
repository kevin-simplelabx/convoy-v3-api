# The client's contact answers from the emailed link: Confirm → "confirmed" (waiting for Convoy to approve), This Is Not
# Right → "declined" ("Client said this is not right"). The link works once (the row leaves "sent") and for 7 days.
# Returns the outcome for the page: :confirmed, :declined, :answered (already used), :expired, :invalid.
module StaffAccess
  class Answer < ApplicationService
    def initialize(token:, confirm:)
      @token = token
      @confirm = confirm
    end

    def call
      row = ClientEmailDomain.for_token(@token)
      return [ :invalid, nil ] unless row

      row.with_lock do
        next [ :answered, row ] unless row.sent?
        next [ :expired, row ] if row.link_expired?

        if @confirm
          row.update!(status: "confirmed", confirmed_at: Time.current)
          [ :confirmed, row ]
        else
          row.update!(status: "declined", decided_at: Time.current, decided_by_name: row.contact_name, reason: ClientEmailDomain::DECLINED_BY_CLIENT)
          [ :declined, row ]
        end
      end
    end
  end
end
