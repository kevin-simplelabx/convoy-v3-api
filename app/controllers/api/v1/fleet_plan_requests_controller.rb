# Plan > Approvals (V4-F3): changes from applied drafts waiting for a School Bus admin (sb) or a manager (mgr). Approve writes
# the change from its date (today when that has passed); Decline leaves the trip where it is.
module Api
  module V1
    class FleetPlanRequestsController < BaseController
      # GET /fleet_plan/requests?status=pending|approved|declined&mine=1 — mine = pending ones the user may decide.
      # meta.waiting_for_you = that count (Plan (n) in the Trips menu).
      def index
        authorize FleetPlanRequest
        kinds = FleetPlan.approver_kinds(current_user)
        scope = FleetPlanRequest.includes(:draft, :from_vehicle, :to_vehicle, :created_by, :decided_by)
        scope = scope.where(status: params[:status]) if FleetPlanRequest::STATUSES.include?(params[:status])
        scope = scope.pending.where(kind: kinds) if ActiveModel::Type::Boolean.new.cast(params[:mine])
        render_page scope.order(Arel.sql("fleet_plan_requests.status = 'pending' DESC"), created_at: :desc), FleetPlanRequestBlueprint,
                    user: current_user, meta: { counts: FleetPlanRequest.group(:status).count, waiting_for_you: FleetPlanRequest.pending.where(kind: kinds).count,
                                                approver_kinds: kinds }
      end

      # POST /fleet_plan/requests/:id/approve { note, notice: send_now|send_later|keep_pending (default)|dont_send, send_at, notify_now }
      def approve
        request = find_request
        result = FleetPlan::DecideRequest.call(request:, user: current_user, approve: true, note: params[:note], notice: params[:notice], send_at: params[:send_at],
                                               notify_now: params[:notify_now])
        render json: { data: FleetPlanRequestBlueprint.render_as_hash(result.request, user: current_user), meta: { written: result.written, notices: result.notices } }
      end

      # POST /fleet_plan/requests/:id/decline { note }
      def decline
        request = find_request
        result = FleetPlan::DecideRequest.call(request:, user: current_user, approve: false, note: params[:note])
        render json: { data: FleetPlanRequestBlueprint.render_as_hash(result.request, user: current_user), meta: { written: false } }
      end

      private

      def find_request
        FleetPlanRequest.find(params[:id]).tap { authorize it }
      end
    end
  end
end
