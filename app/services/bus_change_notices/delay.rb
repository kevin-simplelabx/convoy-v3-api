# Delay To on the Bus Change Notices page: the hour the ticked notices go out (`send_at` nil = Keep Pending), checked against the
# earliest first run among them. Takes pending ones and Don't Send ones (they wait again) whose first run has not started.
# Returns { delayed: [notices], skipped: [ids] }.
module BusChangeNotices
  class Delay < ApplicationService
    def initialize(ids:, send_at:, user:, now: Time.current)
      @ids = Array(ids).map(&:to_i).uniq
      @send_at = BusChangeNotices.parse_send_at(send_at)
      @user = user
      @now = now
    end

    def call
      raise Error.new("Tick the notices to delay", field: :ids) if @ids.empty?
      raise Error.new("#{@ids.size} notices are ticked. Delay at most #{SendMany::MAX} at a time", field: :ids) if @ids.size > SendMany::MAX

      ids = BusChangeNotice.transaction do
        rows = BusChangeNotice.where(id: @ids).order(:id).lock.to_a
        rows.select! { it.sendable?(@now) && it.first_run_at > @now }
        check!(rows.map(&:first_run_at).min) if rows.any?
        rows.each { it.update!(status: "pending", send_at: @send_at, decided_by: nil, decided_at: nil) }
        rows.map(&:id)
      end
      delayed = BusChangeNotice.where(id: ids).includes(:trip, :from_vehicle, :to_vehicle, :created_by, :decided_by).order(:first_run_at, :id).to_a
      { delayed:, skipped: @ids - ids }
    end

    private

    def check!(first)
      return BusChangeNotices.check_send_at!(@send_at, now: @now, first:) if @send_at

      raise Error.new("A trip starts in under 1 hour: only Send Now is left", field: :send_at) if first - ASK_FROM <= @now
    end
  end
end
