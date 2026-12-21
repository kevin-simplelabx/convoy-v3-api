# A bus's Plan goals (Goals for <plate>): target a month, stretch goal as a % above the target, fixed costs a month for this bus, and
# its place in the manual bus order. Empty = the company default for its size; saving nothing removes the row.
module Api
  module V1
    class FleetPlanVehicleGoalsController < BaseController
      before_action :set_vehicle, except: :order

      # GET /fleet_plan/vehicles/:id/goals — what is set on the bus and what counts (target, stretch, fixed costs with their parts,
      # energy and maintenance per km), each cost line with source / reason / band / note as on the board's break-even breakdown.
      def show
        authorize FleetPlanVehicleGoal
        render_goals
      end

      # PATCH /fleet_plan/vehicles/:id/goals { target, stretch_pct, fixed_monthly, position } — null or "" clears a value.
      def update
        authorize FleetPlanVehicleGoal
        goal = @vehicle.plan_goal || @vehicle.build_plan_goal(company_id: @vehicle.company_id)
        goal.assign_attributes(goal_params.to_h.transform_values(&:presence))
        goal.blank_goal? ? goal.destroy! : goal.save!
        @vehicle.association(:plan_goal).reset
        render_goals
      end

      # PATCH /fleet_plan/order { vehicle_ids: [3, 1, 2] } — the manual bus order, saved for everyone (the sort menu choice stays in the
      # browser). Answers the saved order as [{ id, plate, position }].
      def order
        authorize FleetPlanVehicleGoal
        buses = FleetPlan::SetOrder.call(vehicle_ids: params[:vehicle_ids])
        render json: { data: buses.each_with_index.map { |v, i| { id: v.id, plate: v.plate, position: i } } }
      end

      private

      def set_vehicle
        @vehicle = Vehicle.kept.find(params[:id])
      end

      def goal_params = params.permit(:target, :stretch_pct, :fixed_monthly, :position)

      def render_goals
        render json: { data: FleetPlan::VehicleGoals.call(vehicle: @vehicle).merge(can_edit: policy(FleetPlanVehicleGoal).update?) }
      end
    end
  end
end
