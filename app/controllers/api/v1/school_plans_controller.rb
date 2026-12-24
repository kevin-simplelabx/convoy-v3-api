# School Bus › Route Plans: a school's plans of a session, one plan, Draw Routes (an empty plan to draw by hand), rename
# / dates, delete a draft, comments, Compare Plans (routing service /diff), and Undo / Redo of the plan's changes
# (V8-F1, Plans::Steps: every change answers meta.step; comments, adopt and cancel schedule are not steps).
module Api
  module V1
    class SchoolPlansController < BaseController
      include PlanSteps

      INCLUDES = [ :school, :created_by, :comments, { routing_run: [] }, { routes: [ :attendant, :charges, :pay_to_operator, { prices: :created_by, vehicle_changes: %i[vehicle created_by], stops: %i[riders stop stop_point] } ] } ].freeze

      # GET /schools/:school_id/plans?session=am
      def index
        school = find_school
        authorize Stop, :index?
        list = school.plans.includes(:school, :created_by, :comments, :routes).order(created_at: :desc, id: :desc)
        list = list.where(session: params[:session]) if params[:session].present?
        render_list list, SchoolPlanBlueprint
      end

      # GET /schools/:school_id/routes?date= — the routes of the plans in use that day (AM, PM, CCA): the route picker of
      # School route notices.
      def running_routes
        school = find_school
        authorize Stop, :index?
        date = params[:date].present? ? Date.iso8601(params[:date]) : Date.current
        routes = SchoolRoute.where(plan: school.plans.running_between(date, date)).includes(:plan, vehicle_changes: :vehicle)
                            .sort_by { [ SchoolPlan::SESSIONS.keys.index(it.plan.session), it.number ] }
        render json: { data: routes.map { running_route(it, date) } }
      end

      # POST /schools/:school_id/plans { session, date } — Draw Routes: an empty plan for the Plan For date (default today),
      # every rider of the session unassigned.
      def create
        school = find_school
        authorize Stop, :update?
        date = params[:date].present? ? Date.iso8601(params[:date]) : Date.current
        plan = Plans::Draw.call(school, session: params.require(:session), date:, user: current_user)
        @plan_step = plan.steps.last
        render_plan find(plan.id), status: :created
      rescue Date::Error
        raise ApplicationService::Error.new("The date cannot be read. Enter it like 2026-11-02", field: :date)
      end

      def show
        authorize Stop, :index?
        render_data find, SchoolPlanBlueprint, view: :detail
      end

      # PATCH /plans/:id { plan: { name, effective_from, effective_to } }
      def update
        authorize Stop, :update?
        plan = find
        attrs = params.expect(plan: %i[name effective_from effective_to])
        dates = false
        plan_step(plan, attrs.keys == [ "name" ] ? "Rename plan" : "Change plan dates") do
          plan.update!(attrs)
          dates = plan.saved_changes.keys.intersect?(%w[effective_from effective_to])
        end
        if plan.in_use && dates
          AcademicYears.resync(plan.school)
          Plans::AssignRiders.call(plan) # a scheduled AM plan moved to today or earlier starts now
        end
        render_plan find
      end

      # DELETE /plans/:id — a draft plan is deleted (kept for Undo: data { id, deleted: true }, meta.step).
      def destroy
        authorize Stop, :update?
        plan = SchoolPlan.kept.where(school: policy_scope(School)).find(params[:id])
        plan_step(plan, "Delete plan") { Plans::Destroy.call(plan) }
        render json: { data: { id: plan.id, deleted: true }, meta: step_meta }
      end

      # POST /plans/:id/undo { step } — undo the step the FE holds (the plan's latest, made by this user); 409 stale when
      # it is not. The answer is the plan as it is now (deleted: true when the undo deleted it) and meta { step, message }.
      def undo = undo_or_redo(forward: false)

      # POST /plans/:id/redo { step } — redo the step undone last.
      def redo = undo_or_redo(forward: true)

      # POST /plans/:id/comments { body }
      def comment
        authorize Stop, :update?
        plan = find
        plan.comments.create!(body: params.require(:body).to_s.strip, user: current_user)
        render_data find, SchoolPlanBlueprint, view: :detail, status: :created
      end

      # DELETE /plans/:id/comments/:comment_id
      def uncomment
        authorize Stop, :update?
        find.comments.find(params[:comment_id]).destroy!
        head :no_content
      end

      # POST /plans/:id/adopt { from }
      def adopt
        authorize Stop, :update?
        from = params[:from].present? ? Date.iso8601(params[:from]) : nil
        Plans::Adopt.call(SchoolPlan.kept.where(school: policy_scope(School)).find(params[:id]), from:, user: current_user)
        render_data find, SchoolPlanBlueprint, view: :detail
      rescue Date::Error
        raise ApplicationService::Error.new("Pick the date the plan starts", field: :from)
      end

      # POST /plans/:id/cancel_adoption — a scheduled plan back to draft.
      def cancel_adoption
        authorize Stop, :update?
        Plans::Adopt.cancel(SchoolPlan.kept.where(school: policy_scope(School)).find(params[:id]))
        render_data find, SchoolPlanBlueprint, view: :detail
      end

      # GET /plans/:id/estimate?month=2026-11 — the plan's revenue, operator cost and profit for a month (finance / finview).
      def estimate
        plan = SchoolPlan.kept.where(school: policy_scope(School)).find(params[:id])
        authorize plan.school, :money_view?
        month = params[:month].present? ? Date.strptime(params[:month], "%Y-%m") : Date.current
        render json: { data: Plans::Estimate.call(plan, month:) }
      rescue Date::Error
        raise ApplicationService::Error.new("The month cannot be read. Enter it like 2026-11", field: :month)
      end

      # GET /plans/:id/compare?with=:other_id
      def compare
        authorize Stop, :index?
        plan = find
        other = find(params.require(:with))
        diff = Routing::Client.current.diff(Plans::EngineShape.call(plan), Plans::EngineShape.call(other))
        render json: { data: diff.merge("a" => plan.name, "b" => other.name) }
      end

      private

      def running_route(route, date)
        bus = route.vehicle_changes.select { it.effective_from <= date }.last&.vehicle
        { id: route.id, label: route.label, session: route.plan.session, plan_id: route.school_plan_id, riders_count: route.riders_count,
          start_time: route.start_time_hm, end_time: route.end_time_hm, vehicle_plate: bus&.plate }
      end

      def find_school = policy_scope(School).find(params[:school_id])
      def find(id = params[:id], scope: SchoolPlan.kept) = scope.where(school: policy_scope(School)).includes(*INCLUDES).find(id)

      def render_plan(plan, status: :ok, meta: {})
        render json: { data: SchoolPlanBlueprint.render_as_hash(present(plan), view: :detail), meta: meta.merge(step_meta) }, status:
      end

      # A deleted plan can be undone too (Delete Plan, Run Routing undone).
      def undo_or_redo(forward:)
        plan = SchoolPlan.where(school: policy_scope(School)).find(params[:id])
        held = plan.steps.find_by(id: params.require(:step))
        authorize Stop, :update?
        authorize Stop, held.permission.to_sym if held && held.permission != "update?"
        @plan_step = forward ? Plans::Steps.redo(plan, params[:step], user: current_user) : Plans::Steps.undo(plan, params[:step], user: current_user)
        render_plan find(plan.id, scope: SchoolPlan), meta: { message: "#{forward ? 'Redone' : 'Undone'}: #{@plan_step.label}" }
      end
    end
  end
end
