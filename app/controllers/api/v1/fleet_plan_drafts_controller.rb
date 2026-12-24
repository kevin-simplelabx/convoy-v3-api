# Plan drafts (V4-F3): New Draft / Edit / Delete, moves and driver changes (each answers the draft's board, Q1), Live changed since
# this draft (list + Keep My Plan / Take Live / Add to Draft / Noted), Compare with Live (also the Apply dialog) and Apply.
# Undo is the FE sending the opposite move / driver change (FE doc § Undo). Every change takes `lock_version` (409 when the draft
# changed since it was loaded); an applied draft can't change (422 applied).
module Api
  module V1
    class FleetPlanDraftsController < BaseController
      include WorkspaceWrites
      announces_saves :plan
      announces_saves :scheduler, only: :apply # Apply writes to Live

      before_action :set_draft, except: %i[index create]

      # GET /fleet_plan/drafts?status=draft|applied|all (default all; open drafts first, then the newest)
      def index
        authorize FleetPlanDraft
        scope = FleetPlanDraft.with_counts.includes(:created_by, :applied_by)
        scope = scope.where(status: params[:status]) if FleetPlanDraft::STATUSES.include?(params[:status])
        render_page scope.order(Arel.sql("fleet_plan_drafts.status = 'applied'"), updated_at: :desc, id: :desc), FleetPlanDraftBlueprint
      end

      def show
        render_data @draft, FleetPlanDraftBlueprint
      end

      # POST /fleet_plan/drafts { name, effective_from, note, copy_from_id }
      def create
        authorize FleetPlanDraft
        source = params[:copy_from_id].presence && FleetPlanDraft.find(params[:copy_from_id])
        draft = FleetPlan::Drafts::Create.call(user: current_user, name: params[:name], effective_from: params[:effective_from], # blank = 422 from the service
                                               note: params[:note], copy_from: source)
        render_data draft, FleetPlanDraftBlueprint, status: :created
      end

      # PATCH /fleet_plan/drafts/:id { name, note, effective_from, lock_version } — a new date takes a new base from Live.
      def update
        draft = FleetPlan::Drafts::Update.call(draft: @draft, attributes: params.permit(:name, :note, :effective_from).to_h, lock_version: params[:lock_version])
        render_data draft, FleetPlanDraftBlueprint
      end

      # DELETE /fleet_plan/drafts/:id — an applied draft is kept (with its version and requests).
      def destroy
        raise ApplicationService::Error.new("An applied draft is kept with its version, so it can't be deleted", code: "applied") if @draft.applied?

        @draft.lock_version = params[:lock_version].to_i if params[:lock_version].present?
        @draft.destroy!
        head :no_content
      end

      # PATCH /fleet_plan/drafts/:id/items/:key { vehicle_id (null = Unassigned), lock_version } → the draft's board
      def move
        ensure_not_held!([ params[:key].to_s ], page: :plan, draft_id: @draft.id)
        @saved_keys = [ params[:key].to_s ]
        FleetPlan::Drafts::Move.call(draft: @draft, key: params[:key], vehicle_id: params[:vehicle_id], lock_version: params[:lock_version])
        render_board
      end

      # PATCH /fleet_plan/drafts/:id/drivers/:vehicle_id { driver_id (null = none), lock_version } → the draft's board
      def driver
        FleetPlan::Drafts::SetDriver.call(draft: @draft, vehicle_id: params[:vehicle_id], driver_id: params[:driver_id], lock_version: params[:lock_version])
        render_board
      end

      # GET /fleet_plan/drafts/:id/live_changes
      def live_changes
        rows = FleetPlan::Drafts::LiveChanges.call(draft: @draft)
        render json: { data: rows, meta: { count: rows.size, counts: { "moved" => 0, "added" => 0, "removed" => 0 }.merge(rows.map { it[:change] }.tally) } }
      end

      # POST /fleet_plan/drafts/:id/live_changes/:key { decision: keep|take|add|noted, lock_version } → the draft's board
      def review
        FleetPlan::Drafts::Review.call(draft: @draft, key: params[:key], decision: params.require(:decision), lock_version: params[:lock_version])
        render_board
      end

      # GET /fleet_plan/drafts/:id/compare
      def compare
        render json: { data: FleetPlan::Drafts::Compare.call(draft: @draft, user: current_user) }
      end

      # POST /fleet_plan/drafts/:id/apply { notice: send_now|send_later|keep_pending|dont_send, send_at, notice_soon: send_now|dont_send, notify_now, pay: { key => amount }, force, lock_version }
      def apply
        result = FleetPlan::Apply.call(draft: @draft, user: current_user, notice: params[:notice], send_at: params[:send_at],
                                         notice_soon: params[:notice_soon], notify_now: params[:notify_now],
                                       pay: params.fetch(:pay, {}).permit!.to_h, force: params[:force], lock_version: params[:lock_version])
        render json: { data: FleetPlanDraftBlueprint.render_as_hash(result.draft.reload),
                       meta: { written: result.written, waiting: result.requests.size, request_ids: result.requests.map(&:id), drivers: result.drivers,
                               notices: result.notices, version_id: result.version.id } }
      end

      private

      def set_draft
        @draft = FleetPlanDraft.find(params[:id])
        authorize @draft
      end

      def render_board
        render json: { data: FleetPlan::Board.call(date: nil, draft: @draft.reload, one_off: flag(:one_off), show_sb_operator: flag(:show_sb_operator)) }
      end

      def flag(name) = ActiveModel::Type::Boolean.new.cast(params[name]) || false
    end
  end
end
