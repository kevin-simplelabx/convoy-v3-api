# The parent's reply to a change the company confirmed at a higher fare or from another date (the Convoy App), kept on the
# offer: Active from the offer's date and, in the same transaction, into the route plans on the bus the office picked (told when it
# said), or Not Agreed for the company to decide.
module BusRequests
  class Agree < ApplicationService
    def initialize(req, yes:, account: nil)
      @req = req
      @yes = yes
      @account = account
    end

    def call
      ApplicationRecord.transaction do
        BusRequests.lock!(@req.school, [ @req ])
        raise Error, "This request is not waiting for the parent" unless @req.waiting_for_parent?

        what = AskParent.call(@req, amount: @req.offer&.amount, from_on: @req.offer&.from_on) == "date" ? "date" : "fare"
        @yes ? @req.offer&.accept!(by: @account) : @req.offer&.decline!
        @req.update!(status: @yes ? "Active" : "Not Agreed", effective_on: (@req.offer&.from_on if @yes) || @req.effective_on)
        @req.log!(@yes ? "Parent agreed to the new #{what}" : "Parent did not agree to the new #{what}", by: "Parent")
        if @yes
          PlanSync.call(@req)
          ConvoyApp::Parents::MoveHome.call(@req)
        end
      end
      @req
    end
  end
end
