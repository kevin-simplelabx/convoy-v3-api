# Send / Send N Selected on the Bus Change Notices page and Send in the bell: every pending notice among `ids` (the company's
# own; others are not found). Returns { sent: [notices], skipped: [ids] }: skipped = not pending any more (already sent,
# dropped, or closed by Convoy) or unknown.
module BusChangeNotices
  class SendMany < ApplicationService
    MAX = 200

    def initialize(ids:, user:, now: Time.current)
      @ids = Array(ids).map(&:to_i).uniq
      @user = user
      @now = now
    end

    def call
      raise Error, "Pick the notices to send" if @ids.empty?
      raise Error, "Send at most #{MAX} notices at a time" if @ids.size > MAX

      found = BusChangeNotice.where(id: @ids).includes(:trip, :from_vehicle, :to_vehicle).order(:first_run_at).to_a
      results = found.map { |n| [ n, Deliver.call(notice: n, as: "sent", user: @user, now: @now) ] }
      sent = results.filter_map { |n, r| n if r&.sent? }
      { sent:, skipped: @ids - sent.map(&:id) }
    end
  end
end
