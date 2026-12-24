# Send / Send N Selected on the Bus Change Notices page and Send in the bell: every pending notice among `ids`, and Don't Send
# ones whose first run has not started (the company's own; others are not found). One message per person. Returns
# { sent: [notices], skipped: [ids] }: skipped = already sent, closed by Convoy, over, or unknown.
module BusChangeNotices
  class SendMany < ApplicationService
    MAX = 200

    def initialize(ids:, user:, now: Time.current)
      @ids = Array(ids).map(&:to_i).uniq
      @user = user
      @now = now
    end

    def call
      raise Error.new("Tick the notices to send", field: :ids) if @ids.empty?
      raise Error.new("#{@ids.size} notices are ticked. Send at most #{MAX} at a time", field: :ids) if @ids.size > MAX

      done = Deliver.call(ids: @ids, as: "sent", user: @user, resend: true, now: @now)
      ids = done.select(&:sent?).map(&:id)
      sent = BusChangeNotice.where(id: ids).includes(:trip, :from_vehicle, :to_vehicle, :created_by, :decided_by).order(:first_run_at, :id).to_a
      { sent:, skipped: @ids - ids }
    end
  end
end
