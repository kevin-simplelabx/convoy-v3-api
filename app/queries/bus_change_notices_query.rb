# Bus Change Notices page (V4-E1). Filters: status pending (default) | sent | auto | not_sent | all; source all | plan |
# scheduler; window (trip date, company time zone) all | today | next_2_days | next_7_days | past; q = words in the trip name,
# the message or who is told. Pending and upcoming rows soonest first; Past newest first.
# counts: rows per status under the other filters (the status chips); pending_total: every pending notice (the menu badge);
# total: every listed notice, no filter ("No notices yet" vs "No notices match").
class BusChangeNoticesQuery
  STATUSES = %w[pending sent auto not_sent all].freeze
  SOURCES = %w[all plan scheduler].freeze
  WINDOWS = %w[all today next_2_days next_7_days past].freeze

  attr_reader :status, :source, :window

  def initialize(params = {}, now: Time.current)
    @status = params[:status].presence_in(STATUSES) || "pending"
    @source = params[:source].presence_in(SOURCES) || "all"
    @window = params[:window].presence_in(WINDOWS) || "all"
    @q = params[:q].to_s.strip
    @now = now
  end

  def rows
    scope = filtered.includes(:trip, :from_vehicle, :to_vehicle, :created_by, :decided_by)
    scope = scope.where(status: @status) unless @status == "all"
    @window == "past" ? scope.order(first_run_at: :desc, id: :desc) : scope.order(:first_run_at, :id)
  end

  def counts
    by = filtered.group(:status).count
    BusChangeNotice::STATUSES.index_with { by.fetch(it, 0) }.merge("all" => by.values.sum)
  end

  def pending_total = BusChangeNotice.listed.pending.count

  def total = BusChangeNotice.listed.count

  def meta = { status:, source:, window:, counts:, pending_total:, total: }

  private

  def filtered
    scope = BusChangeNotice.listed
    scope = scope.where(source: @source) unless @source == "all"
    scope = by_window(scope)
    return scope if @q.empty?

    like = "%#{ActiveRecord::Base.sanitize_sql_like(@q)}%"
    scope.where("bus_change_notices.title ILIKE :q OR bus_change_notices.message ILIKE :q OR array_to_string(bus_change_notices.audience, ' ') ILIKE :q", q: like)
  end

  def by_window(scope)
    today = Time.zone.today
    case @window
    when "today" then scope.where(first_run_at: today.all_day)
    when "next_2_days" then scope.where(first_run_at: today.beginning_of_day..(today + 1).end_of_day)
    when "next_7_days" then scope.where(first_run_at: today.beginning_of_day..(today + 6).end_of_day)
    when "past" then scope.where(first_run_at: ...@now)
    else scope
    end
  end
end
