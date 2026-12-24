# Bus Change Notices page (V4-E1, V7-B1). Tabs: to_send (default: Send Later and Keep Pending) | sent (sent_by = admin |
# automatic; blank = both) | not_sent | all. Filters: source all | plan | scheduler; window (trip date, company time zone)
# all | today | next_2_days | next_7_days | past; q = words in the trip name, the message or who is told. Soonest first (all:
# to send on top); Past newest first.
# counts: rows per tab under the other filters; pending_total: every pending notice (the menu badge); total: every listed
# notice, no filter ("No notices yet" vs "No notices match").
class BusChangeNoticesQuery
  TABS = { "to_send" => %w[pending], "sent" => BusChangeNotice::SENT, "not_sent" => %w[not_sent], "all" => BusChangeNotice::STATUSES }.freeze
  SENT_BY = { "admin" => "sent", "automatic" => "auto" }.freeze
  SOURCES = %w[all plan scheduler].freeze
  WINDOWS = %w[all today next_2_days next_7_days past].freeze

  attr_reader :tab, :sent_by, :source, :window

  def initialize(params = {}, now: Time.current)
    @tab = params[:tab].presence_in(TABS.keys) || "to_send"
    @sent_by = params[:sent_by].presence_in(SENT_BY.keys) if @tab == "sent"
    @source = params[:source].presence_in(SOURCES) || "all"
    @window = params[:window].presence_in(WINDOWS) || "all"
    @q = params[:q].to_s.strip
    @now = now
  end

  def rows
    scope = filtered.includes(:trip, :from_vehicle, :to_vehicle, :created_by, :decided_by)
    scope = scope.where(status: @sent_by ? SENT_BY.fetch(@sent_by) : TABS.fetch(@tab)) unless @tab == "all"
    return scope.order(first_run_at: :desc, id: :desc) if @window == "past"

    scope = scope.order(Arel.sql("bus_change_notices.status <> 'pending'")) if @tab == "all"
    scope.order(:first_run_at, :id)
  end

  def counts
    by = filtered.group(:status).count
    TABS.transform_values { |statuses| statuses.sum { by.fetch(it, 0) } }
  end

  def pending_total = BusChangeNotice.listed.pending.count

  def total = BusChangeNotice.listed.count

  def meta = { tab:, sent_by:, source:, window:, counts:, pending_total:, total: }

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
