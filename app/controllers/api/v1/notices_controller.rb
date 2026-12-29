# Notices page and Send Notice (trip drawer): tabs Active, Scheduled, Ended with search; End Now (active), Edit (scheduled),
# Duplicate, Delete (not active).
module Api
  module V1
    class NoticesController < BaseController
      FIELDS = [ :audience, :trip_id, :school_id, :whatsapp, :starts_at, :ends_at, :notice_template_id, :message, { audiences: [], channels: [] } ].freeze

      INCLUDES = [ :created_by, :ended_by, :deliveries, :school, :route_targets, { trip: :client, runs: PointsAtTripLine::RUN } ].freeze

      # GET /notices?state=active|scheduled|ended &q= &trip_id= — the Notices page (meta.counts: the three tabs; meta.total: every
      # notice of the company, no filter, so the FE tells "No notices yet" from "No notices match").
      # Active and Scheduled: soonest start first; Ended: latest end first.
      def index
        authorize Notice
        now = Time.current
        base = policy_scope(Notice).search(params[:q])
        base = base.where(trip_id: params[:trip_id]) if params[:trip_id].present?
        scope = base.in_state(params[:state], now).includes(*INCLUDES)
        scope = case params[:state]
        when "ended" then scope.order(Arel.sql("COALESCE(notices.ended_at, notices.ends_at) DESC"))
        when "active", "scheduled" then scope.order(:starts_at)
        else scope.order(starts_at: :desc)
        end
        render_page scope, NoticeBlueprint,
                    meta: { counts: Notice::STATES.index_with { |st| base.in_state(st, now).count }, total: policy_scope(Notice).count }
      end

      def show
        render_data authorize(find), NoticeBlueprint
      end

      # POST { notice: {...}, start: now | at, period_minutes, run_keys: ["all"] | ["d1r0", ...] }
      def create
        save(authorize(Notice.new), :created)
      end

      def update
        save(authorize(find), :ok)
      end

      def end_now
        notice = authorize find
        raise ApplicationService::Error, "Only an active notice can be ended" unless notice.state == "active"

        notice.update!(ended_at: Time.current, ended_by: current_user)
        ::ConvoyApp::Alerts.safely { ::ConvoyApp::Alerts.notice_ended(notice) }
        render_data notice, NoticeBlueprint
      end

      # GET /notices/audiences?trip_id= | school_id= — who a notice for this trip / school can go to (Send To card):
      # { group, hint, options [{ key, label, description, delivery, available }], default }. No trip yet: empty options.
      def audiences
        authorize Notice, :create?
        notice = if params[:school_id].present?
                   Notice.new(audience: "school", school: policy_scope(School).find(params[:school_id]))
        else
                   Notice.new(audience: "trip", trip: params[:trip_id].presence && policy_scope(Trip).kept.find(params[:trip_id]))
        end
        render json: { data: Notices::Audiences.for(notice).to_h }
      end

      # A copy to send again, starting now for the same length of time (its audiences are checked again: the trip may
      # have changed).
      def duplicate
        src = authorize find, :duplicate?
        copy = src.dup.tap do |n|
          n.assign_attributes(starts_at: Time.current, ends_at: Time.current + (src.ends_at - src.starts_at), ended_at: nil, ended_by: nil,
                              created_by: current_user, app_sent_at: nil)
          src.runs.each { |r| n.runs.build(run_line: r.run_line) }
          src.route_targets.each { |r| n.route_targets.build(school_route_id: r.school_route_id) }
        end
        Notices::Save.call(notice: copy, attributes: {}, user: current_user, start: "at")
        render_data find_by(copy.id), NoticeBlueprint, status: :created
      end

      def destroy
        authorize(find).destroy!
        head :no_content
      end

      private

      def find = find_by(params[:id])

      def save(notice, status)
        attrs = params.require(:notice).permit(*FIELDS)
        Notices::Save.call(notice:, attributes: attrs, user: current_user, start: params[:start] || (notice.new_record? ? "now" : "at"),
                           period_minutes: params[:period_minutes], run_keys: params[:run_keys], route_ids: params[:route_ids])
        render_data find_by(notice.id), NoticeBlueprint, status:
      end

      def find_by(id) = policy_scope(Notice).includes(*INCLUDES).find(id)
    end
  end
end
