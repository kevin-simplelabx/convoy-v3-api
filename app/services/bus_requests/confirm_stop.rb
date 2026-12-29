# Confirm a Stop Service: the last day and a note to the parent. A last day before the notice allows stops the bus
# earlier, but fees still run to the end of the notice (pay_to). The child leaves the route plans the day after the last day, in the
# same transaction, with who is told when (Telling).
module BusRequests
  class ConfirmStop < ApplicationService
    def initialize(req, last_on:, note:, user:, tell: nil)
      @req = req
      @last = last_on.presence && Date.parse(last_on.to_s)
      @note = note.to_s.strip
      @user = user
      @tell = tell
    end

    def call
      raise Error, "Only a stop request waiting for a decision can be confirmed" unless @req.kind == "stop" && @req.status == "Requested"
      raise Error.new("Pick the last day the child rides", field: :last_on) unless @last
      raise Error.new("The last day #{Company.date_text(@last)} is in the past. Pick today or later", field: :last_on) if @last < Date.current

      pay_to = @req.earliest_on && @last < @req.earliest_on ? @req.earliest_on : @last
      ApplicationRecord.transaction do
        BusRequests.lock!(@req.school, [ @req ])
        @req.update!(status: "Stopping", last_on: @last, confirmed_at: Time.current, confirmed_by: @user, confirm_note: @note.presence, pay_to:,
                     **Telling.columns(@tell, day: @last + 1))
        @req.log!("Confirmed. Last day #{Company.date_text(@last)}. Fees charged up to #{Company.date_text(pay_to)}" \
                  "#{". Note to the parent: #{@note}" if @note.present?}", by: @user)
        PlanSync.call(@req, user: @user)
      end
      @req
    rescue Date::Error
      raise Error.new("Pick the last day the child rides", field: :last_on)
    end
  end
end
