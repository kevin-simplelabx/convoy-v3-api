# Confirm a Change of Address (the new pick-up point and the fare from the move date) or a Change of Service (the fare
# after it). A higher fare waits for the parent to agree in the Convoy App; otherwise it is Active and goes into the
# route plans from its date (and a move sent with "Update the Family's residential address" moves the app Family's home).
# From Not Agreed this is Change the Fare.
module BusRequests
  class ConfirmChange < ApplicationService
    def initialize(req, amount:, note:, user:, stop: nil)
      @req = req
      @amount = amount.to_s.gsub(/[^\d.]/, "").to_d
      @note = note.to_s.strip
      @stop = stop.to_s.strip
      @user = user
    end

    def call
      raise Error, "Only a change of address or service is confirmed here" unless %w[adr svc].include?(@req.kind)
      raise Error, "This request is not waiting for a decision" unless OPEN.include?(@req.live_status)
      raise Error.new(@req.kind == "adr" ? "Enter the new monthly fare, more than 0" : "Enter the monthly fare, more than 0", field: :amount) unless @amount.positive?
      raise Error.new("Enter the new pick-up point", field: :stop) if @req.kind == "adr" && @stop.empty?

      up = @amount > @req.current_fare.to_d
      when_txt = "from #{Company.date_text(@req.effective_on)}"
      text = if @req.kind == "adr"
               "New pick-up #{@stop}, S$#{format('%.2f', @amount)} a month #{when_txt}#{up ? '. Waiting for the parent to agree' : '. Applies from the move date'}"
      else
               "#{BusRequest.service_text(@req.am, @req.pm, @req.cca)} #{when_txt} at S$#{format('%.2f', @amount)} a month" \
                 "#{up ? '. Waiting for the parent to agree' : '. Applies from that date'}#{". Note to the parent: #{@note}" if @note.present?}"
      end
      ApplicationRecord.transaction do
        @req.update!(quote_amount: @amount, quote_base: Fare.base(@req)[:amount], quote_unit: "month", quote_note: @note.presence, quoted_at: Time.current,
                     quoted_by: @user, new_stop: @req.kind == "adr" ? @stop : @req.new_stop, status: up ? "Accepted" : "Active", agree: up ? "wait" : nil,
                     reason: nil)
        @req.log!(text, by: @user)
      end
      unless up
        PlanSync.call(@req, user: @user)
        ConvoyApp::Parents::MoveHome.call(@req)
      end
      @req
    end
  end
end
