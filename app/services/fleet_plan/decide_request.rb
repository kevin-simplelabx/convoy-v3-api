# Approve / Decline a Plan request (logic/mixins/plan.js pnDecide). Only an approver of its kind (FleetPlan.approver_kinds).
# Approve writes the move from the request's date (today when that date has passed) through FleetPlan::Write, under the trip's /
# route's advisory lock; its notice follows the V4-E1 rule from now (notice default `keep_pending`: within 7 days it waits
# in the approver's bell, as the note says; under 1 hour it is sent at once unless `dont_send`). When the item is no longer in Live, or Live already has it on that bus, nothing is
# written and the note says why. Decline leaves the item where it is.
module FleetPlan
  class DecideRequest < ApplicationService
    Result = Data.define(:request, :written, :notices)

    def initialize(request:, user:, approve:, note: nil, notice: nil, send_at: nil, notify_now: false, now: Time.current)
      @request = request
      @user = user
      @approve = approve
      @note = note.to_s.strip.presence
      @notice = notice.presence
      @send_at = send_at
      @notify_now = notify_now
      @now = now
    end

    def call
      raise Error.new(BusChangeNotices::CHOICES_TEXT, field: :notice) if @notice && !BusChangeNotices::CHOICES.include?(@notice.to_s)

      send_at = BusChangeNotices.parse_send_at(@send_at)
      BusChangeNotices.check_send_at!(send_at, now: @now) if send_at

      writer = nil
      written = FleetPlanRequest.transaction do
        @request.lock!
        raise Error.new("This change was already #{@request.status}. Reload the list", code: "decided") unless @request.pending?
        raise Error.new(@request.kind == "sb" ? "Only a School Bus admin can decide this" : "Only a manager can decide this", code: "forbidden") unless
          FleetPlan.approver_kinds(@user).include?(@request.kind)

        next decide("declined", @note) unless @approve

        date = [ @request.effective_from, @now.to_date ].max
        item = Live.call(date:, money: false).find { it.key == @request.item_key }
        next decide("approved", @note, "No longer in Live on #{format(date)}, nothing was changed") unless item
        next decide("approved", @note, "Already on #{@request.to_vehicle&.plate || 'Unassigned'} in Live") if item.vehicle_id == @request.to_vehicle_id

        writer = Write.new(draft: @request.draft, user: @user, effective_from: date, notice: @notice, send_at:, default_notice: "keep_pending",
                           notify_now: @notify_now, now: @now)
        Occurrences::Sync.lock!(trips: [ item.trip ].compact, routes: [ item.route ].compact)
        writer.moves([ Write::Move.new(item:, from: item.vehicle_id, to: @request.to_vehicle_id, pay: @request.pay_amount) ])
        decide("approved", @note, date > @request.effective_from ? "Written from #{format(date)}" : nil)
        true
      end
      Result.new(request: @request, written:, notices: writer&.deliver!)
    end

    private

    # Returns false (nothing written).
    def decide(status, *notes)
      note = notes.compact.join(". ").presence
      @request.update!(status:, decided_by: @user, decided_at: @now, note: note || @request.note)
      false
    end

    def format(date) = @request.company.format_date(date)
  end
end
