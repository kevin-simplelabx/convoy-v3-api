# School Bus › Route Plans › route drawer and map tools: a route's stops and riders (re-timed), New Route, bus type,
# lock / hide, attendant, delete, Reset Route; Route Again on a plan (a background run like Run Routing). Every change is
# an Undo / Redo step (PlanSteps, V8-F1): meta.step.
module Api
  module V1
    class SchoolRoutesController < BaseController
      include PlanSteps

      # PUT /routes/:id/stops { stops: [{ stop_point_id, riders: [rid] }], vias: [[[lat, lng], …], …] }
      def update_stops
        route = find
        authorize Stop, :update?
        plan_step(route.plan, "Edit #{route.label}") { Plans::Edit.new(route.plan).set_stops(route, stop_entries, vias: params[:vias]) }
        render_plan(route.plan)
      end

      # POST /plans/:plan_id/routes { bus_type, stops: [{ stop_point_id, riders }] } — New Route (locked, drawn by hand).
      def create
        plan = find_plan
        authorize Stop, :update?
        type = params.require(:bus_type)
        plan_step(plan, "New route") { Plans::Edit.new(plan).add_route(stop_entries, type:) }
        render_plan(plan, status: :created)
      end

      # PATCH /routes/:id { route: { bus_type, locked, hidden, attendant_id } }
      def update
        route = find
        authorize Stop, :update?
        p = params.expect(route: %i[bus_type locked hidden attendant_id])
        plan_step(route.plan, update_label(route, p)) do
          Plans::Edit.new(route.plan).change_type(route, p[:bus_type]) if p[:bus_type].present? && p[:bus_type] != route.bus_type
          route.update!(p.slice(:locked, :hidden, :attendant_id))
        end
        render_plan(route.plan)
      end

      def destroy
        route = find
        authorize Stop, :update?
        plan_step(route.plan, "Delete #{route.label}") { Plans::Edit.new(route.plan).remove_route(route) }
        render_plan(route.plan)
      end

      # POST /routes/:id/reset
      def reset
        route = find
        authorize Stop, :update?
        plan_step(route.plan, "Reset #{route.label}") { Plans::Edit.new(route.plan).reset(route) }
        render_plan(route.plan)
      end

      # POST /routes/:id/optimise — Optimise: the route's stops re-ordered; meta.message is the toast.
      def optimise
        route = find
        authorize Stop, :update?
        message = plan_step(route.plan, "Optimise #{route.label}") { Plans::Edit.new(route.plan).optimise([ route ]) }
        render_plan(route.plan, meta: { message: })
      end

      # POST /plans/:plan_id/optimise — Optimise All (stops inside every route; riders stay on their routes).
      def optimise_all
        plan = find_plan
        authorize Stop, :update?
        message = plan_step(plan, "Optimise all routes") { Plans::Edit.new(plan).optimise(plan.routes.to_a) }
        render_plan(plan, meta: { message: })
      end

      # POST /plans/:plan_id/reset — Reset All: every manual edit cleared, routes drawn by hand removed.
      def reset_all
        plan = find_plan
        authorize Stop, :update?
        message = plan_step(plan, "Reset all routes") { Plans::Edit.new(plan).reset_all }
        render_plan(plan, meta: { message: })
      end

      # POST /plans/:plan_id/route_again { params: {…}, fleet: { MEDIUM_23: 2, SMALL_13: 0 } } — a draft plan only.
      def route_again
        plan = find_plan
        authorize Stop, :update?
        raise ApplicationService::Error, Plans::MergeAgain::BLOCKED if plan.in_use

        keep = plan.routes.where(locked: true).joins(:riders).pluck("school_route_riders.rid").to_set
        overrides = params.fetch(:params, {}).permit!.to_h
        builder = Routing::Input.new(plan.school, plan.session, plan.effective_from, params: (plan.params || {}).merge(overrides))
        input = builder.call
        input[:groups] = input[:groups].filter_map { |g| g.merge(riders: g[:riders].reject { keep.include?(it) }).then { it[:riders].empty? ? nil : it } }
        raise ApplicationService::Error, "Every rider is on a locked route. Unlock a route to route again" if input[:groups].empty?

        fleet = params.fetch(:fleet, {}).permit!.to_h
        if fleet.any?
          types = Array(input[:params]["types"].presence || Routing::Client.current.meta["types"])
          input[:params] = input[:params].merge("types" => types.map { |t| fleet.key?(t["type"]) ? t.merge(fleet[t["type"]].to_i.zero? ? { "on" => false } : { "max" => fleet[t["type"]].to_i }) : t })
        end
        run = RoutingRun.create!(school: plan.school, session: plan.session, plan_date: plan.effective_from, params: input[:params], input:, kind: "again",
                                 target_plan: plan, no_stop_rids: builder.no_stop, conflict_rids: builder.conflicts, created_by: current_user)
        RoutingRunJob.perform_later(run.id)
        render json: { data: { id: run.id, status: run.status, kind: run.kind, plan_id: plan.id } }, status: :accepted
      end

      private

      def plans = SchoolPlan.kept.where(school: policy_scope(School))
      def find = SchoolRoute.where(plan: plans).includes(:plan).find(params[:id])
      def find_plan = plans.find(params[:plan_id])

      def stop_entries
        params.permit(stops: [ :stop_point_id, { riders: [] } ]).to_h.deep_symbolize_keys.fetch(:stops, [])
      end

      def render_plan(plan, status: :ok, meta: {})
        full = SchoolPlan.includes(*SchoolPlansController::INCLUDES).find(plan.id)
        render json: { data: SchoolPlanBlueprint.render_as_hash(present(full), view: :detail), meta: meta.merge(step_meta) }, status:
      end

      # The step's name as Convoy OS words it (the first field changed).
      def update_label(route, p)
        if p[:bus_type].present? && p[:bus_type] != route.bus_type then "Change bus size on #{route.label}"
        elsif p.key?(:locked) then "Lock or unlock #{route.label}"
        elsif p.key?(:hidden) then "Hide or show #{route.label}"
        else "Change attendant on #{route.label}"
        end
      end
    end
  end
end
