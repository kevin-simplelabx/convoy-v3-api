# Confirm a Change of Address (the new pick-up point and the fare from the move date) or a Change of Service (the fare
# after it), as a new fare offer. When the parent has to agree first (AskParent: a higher fare than they accepted, another
# move date) it waits for them in the Convoy App; otherwise it is Active and goes into the route plans from its date (and a
# move sent with "Update the Family's residential address" moves the app Family's home).
# From Not Agreed this is Change the Fare. from: another start date, applied to the request once the parent agrees.
module BusRequests
  class ConfirmChange < ApplicationService
    def initialize(req, amount:, note:, user:, stop: nil, reason: nil, from: nil)
      @req = req
      @amount = amount.to_s.gsub(/[^\d.]/, "").to_d
      @note = note.to_s.strip
      @reason = reason.to_s.strip
      @stop = stop.to_s.strip
      @from = from
      @user = user
    end

    def call
      raise Error, "Only a change of address or service is confirmed here" unless %w[adr svc].include?(@req.kind)
      raise Error, "This request is not waiting for a decision" unless OPEN.include?(@req.live_status)
      raise Error.new(@req.kind == "adr" ? "Enter the new monthly fare, more than 0" : "Enter the monthly fare, more than 0", field: :amount) unless @amount.positive?
      raise Error.new("Enter the new pick-up point", field: :stop) if @req.kind == "adr" && @stop.empty?

      from_on = start
      ask = AskParent.call(@req, amount: @amount, from_on:)
      base = Fare.base(@req)
      ApplicationRecord.transaction do
        @req.offer!(amount: @amount, base: base[:amount], unit: "month", different_stops: base[:quote]&.rule, reason: @reason.presence, note: @note.presence,
                    from_on:, offered_by: @user, offered_at: Time.current)
        @req.update!(new_stop: @req.kind == "adr" ? @stop : @req.new_stop, status: ask ? "Accepted" : "Active", reason: nil,
                     effective_on: ask ? @req.effective_on : from_on)
        @req.log!(text(from_on, ask), by: @user)
      end
      unless ask
        PlanSync.call(@req, user: @user)
        ConvoyApp::Parents::MoveHome.call(@req)
      end
      @req
    end

    private

    def start
      return @req.effective_on if @from.blank?

      date = @from.is_a?(Date) ? @from : Date.parse(@from.to_s)
      raise Error.new("Pick a start date from today", field: :from) if date < Date.current && date != @req.effective_on

      date
    rescue Date::Error
      raise Error.new("Pick the start date", field: :from)
    end

    def text(from_on, ask)
      when_txt = "from #{Company.date_text(from_on)}"
      fare = "S$#{format('%.2f', @amount)} a month"
      why = @reason.present? ? ". Fare changed: #{@reason}" : ""
      if @req.kind == "adr"
        "New pick-up #{@stop}, #{fare} #{when_txt}#{ask ? '. Waiting for the parent to agree' : '. Applies from the move date'}#{why}"
      else
        "#{BusRequest.service_text(@req.am, @req.pm, @req.cca)} #{when_txt} at #{fare}" \
          "#{ask ? '. Waiting for the parent to agree' : '. Applies from that date'}#{why}#{". Note to the parent: #{@note}" if @note.present?}"
      end
    end
  end
end
