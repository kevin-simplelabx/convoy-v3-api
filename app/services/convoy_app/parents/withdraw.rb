# Application Status › Withdraw Request: allowed until the service is confirmed (Active) or declined. An accepted request
# withdrawn before its first invoice is paid tells the company to take the child off the rider list (BusRequests.end_of).
module ConvoyApp
  module Parents
    class Withdraw < ApplicationService
      ALLOWED = [ "Requested", "Under Review", "Accepted", "Waitlisted", "Lapsed" ].freeze

      def initialize(req, account:)
        @req = req
        @account = account
      end

      def call
        raise Error.new("Only a bus service application can be withdrawn here. Call the transport company to change this request", code: "not_withdrawable") unless @req.kind == "new"

        @req.with_lock do
          # Checked on the row as it is now: a first invoice paid meanwhile made it Active.
          raise Error.new("This request can no longer be withdrawn. Call the transport company if you need a change", code: "not_withdrawable") unless ALLOWED.include?(@req.live_status)

          @req.update!(status: "Withdrawn")
          @req.log!("Withdrawn by the parent (#{@account.display_name})", by: "Parent")
        end
        @req
      end
    end
  end
end
