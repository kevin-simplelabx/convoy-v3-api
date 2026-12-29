# Confirm a Change of Address (the new pick-up point and the fare from the move date) or a Change of Service (the fare
# after it), as a new fare offer, with the bus of each session (Picks: the one picked on the map, else the best). When the parent
# has to agree first (AskParent: a higher fare than they accepted, another move date) it waits for them in the Convoy App with
# the seat held; otherwise it is Active and written into the route plans from its date, in the same transaction, with who is told
# when (Telling) (and a move sent with "Update the Family's residential address" moves the app Family's home).
# From Not Agreed this is Change the Fare. from: another start date, applied to the request once the parent agrees.
module BusRequests
  class ConfirmChange < ApplicationService
    # pick: { AM: { route_id:, place:, stop_name: }, PM: … }; tell: { driver_mode:, driver_at:, others_mode:, others_at: }.
    def initialize(req, amount:, note:, user:, stop: nil, reason: nil, from: nil, pick: nil, tell: nil)
      @req = req
      @amount = amount.to_s.gsub(/[^\d.]/, "").to_d
      @note = note.to_s.strip
      @reason = reason.to_s.strip
      @stop = stop.to_s.strip
      @from = from
      @pick = pick
      @tell = tell
      @user = user
    end

    def call
      raise Error, "Only a change of address or service is confirmed here" unless %w[adr svc].include?(@req.kind)

      ApplicationRecord.transaction do
        BusRequests.lock!(@req.school, [ @req ])
        raise Error, "This request is not waiting for a decision" unless OPEN.include?(@req.live_status)
        raise Error.new(@req.kind == "adr" ? "Enter the new monthly fare, more than 0" : "Enter the monthly fare, more than 0", field: :amount) unless @amount.positive?
        raise Error.new("Enter the new pick-up point", field: :stop) if @req.kind == "adr" && @stop.empty?

        confirm(start)
      end
      @req
    end

    private

    def confirm(from_on)
      base = Fare.base(@req, on: from_on)
      explain!(base)
      ask = AskParent.call(@req, amount: @amount, from_on:)
      picks = Picks.new(BusAnswers.new(@req.school), @req, date: from_on, picks: @pick, stop: @stop)
      picks.save!
      @req.offer!(amount: @amount, base: base[:quote]&.amount, cca_amount: base[:cca_amount], unit: base[:unit], different_stops: base[:quote]&.rule, reason: @reason.presence, note: @note.presence,
                  from_on:, offered_by: @user, offered_at: Time.current)
      @req.update!(new_stop: @req.kind == "adr" ? @stop : @req.new_stop, status: ask ? "Accepted" : "Active", reason: nil,
                   effective_on: ask ? @req.effective_on : from_on, **Telling.columns(@tell, day: from_on))
      @req.log!(text(from_on, ask), by: @user)
      return if ask

      PlanSync.call(@req, user: @user)
      ConvoyApp::Parents::MoveHome.call(@req)
    end

    # Another fare than Bus Fares: the parent reads why (the reason, or the note).
    def explain!(base)
      table = base[:quote]&.amount
      return if table.nil? || [ table, base[:amount] ].include?(@amount) || (@req.kind == "svc" && @amount == @req.estimate) || @reason.present? || @note.present?

      raise Error.new("Enter the reason for the different fare. The parent sees it", field: :reason, field_code: "required")
    end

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
      fare = "S$#{format('%.2f', @amount)} a #{@req.offer.unit}"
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
