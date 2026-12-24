# Staff Access › Resend (a row still waiting for the client to confirm): a new link goes out and the old one stops
# working; the 7 days start again. Returns [row, token].
module StaffAccess
  class Resend < ApplicationService
    def initialize(row:)
      @row = row
    end

    def call
      StaffAccess.check_allowed!(@row.client)
      token = @row.with_lock do
        raise Error.new("This domain is not waiting for the client to confirm, so there is nothing to send again. Reload the page", code: "not_waiting") unless @row.sent?

        @row.issue_link.tap { @row.save! }
      end
      StaffAccessMailer.confirm(@row, token).deliver_later
      [ @row, token ]
    end
  end
end
