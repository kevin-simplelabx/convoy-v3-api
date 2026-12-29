# Create or edit a notice (Send Notice from the trip drawer, prefilled with the trip and its timing).
# start: "now" or a time; the end is a period (5..30 min or any) or a time. Who it goes to must suit what it is for
# (Notices::Audiences: 422 audience_not_allowed / not_available_yet / dry_run). A notice in force now goes out at once
# (ConvoyApp::Alerts::Notices: app deliveries + the push / SMS send rows); a scheduled one when it starts (AppAlertsJob).
module Notices
  class Save < ApplicationService
    def initialize(notice:, attributes:, user:, start: "now", period_minutes: nil, run_keys: nil, route_ids: nil)
      @route_ids = route_ids
      @notice = notice
      @attrs = attributes
      @user = user
      @start = start
      @period = period_minutes.presence&.to_i
      @run_keys = run_keys
    end

    def call
      raise Error, "WhatsApp is not available yet" if @attrs.delete(:whatsapp).present?
      raise Error, "An active or ended notice can't be edited. Duplicate it instead" if @notice.persisted? && @notice.state != "scheduled"

      Notice.transaction do
        @notice.assign_attributes(@attrs)
        @notice.created_by ||= @user
        @notice.starts_at = Time.current if @start.to_s == "now"
        @notice.ends_at = @notice.starts_at + @period.minutes if @period && @notice.starts_at
        @notice.message = @notice.notice_template&.message if @notice.message.blank?
        set_runs
        set_routes
        check_audiences
        @notice.save!
        ::ConvoyApp::Alerts.safely { ::ConvoyApp::Alerts::Notices.call(notice: @notice) } if @notice.state == "active"
        @notice
      end
    end

    private

    def set_runs
      return if @run_keys.nil?

      keys = Array(@run_keys).compact_blank
      @notice.all_runs = keys.empty? || keys.include?("all")
      @notice.runs.each(&:mark_for_destruction)
      return if @notice.all_runs? || @notice.trip.nil?

      by_key = @notice.trip.on((@notice.starts_at || Time.current).to_date).runs.index_by(&:key)
      keys.each { |k| @notice.runs.build(trip_run: by_key.fetch(k) { raise Error, "No timing #{k}" }) }
    end

    # School routes: "all" or the routes picked: the school's, of plans in use while the notice runs
    # (GET /schools/:id/routes?date= lists them).
    def set_routes
      return if @route_ids.nil? || !@notice.for_school?

      ids = Array(@route_ids).compact_blank
      @notice.all_runs = ids.empty? || ids.include?("all")
      @notice.route_targets.each(&:mark_for_destruction)
      return if @notice.all_runs?

      from = (@notice.starts_at || Time.current).to_date
      plans = SchoolPlan.where(school_id: @notice.school_id).running_between(from, [ @notice.ends_at&.to_date, from ].compact.max)
      allowed = SchoolRoute.where(plan: plans, id: ids).pluck(:id)
      raise Error, "Pick routes in use at this school" if allowed.size != ids.uniq.size

      allowed.each { |id| @notice.route_targets.build(school_route_id: id) }
    end

    # Only once the trip / school is picked (else the model says what is missing).
    def check_audiences
      return if @notice.for_trip? ? @notice.trip.nil? : @notice.school.nil?

      Audiences.for(@notice).check!(@notice.audiences)
    end
  end
end
