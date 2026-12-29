# Does the parent have to agree to a change (address or service) before it applies? Only when the fare is above what they pay
# now and above the last fare they accepted for this request, or when a move starts on another date than the one they asked
# for or accepted. A fare the school pays is never asked. Returns "fare", "date" or nil.
module BusRequests
  class AskParent < ApplicationService
    def initialize(req, amount:, from_on: nil)
      @req = req
      @amount = amount.to_d
      @from_on = from_on || req.effective_on
    end

    def call
      accepted = @req.accepted_offer
      return "fare" if @amount > [ @req.current_fare.to_d, accepted&.accepted_amount.to_d ].max && !SchoolFares.school_pays?(@req.school, @req.academic_year)

      "date" if @req.kind == "adr" && @from_on != (accepted&.from_on || @req.effective_on)
    end
  end
end
