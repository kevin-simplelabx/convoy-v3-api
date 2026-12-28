# HR > Rate Plans: list, plan (periods in order of priority, times, rates), Save / Save and Lock (the whole plan), Lock /
# Unlock, Delete, Priority and Coverage (while editing: check; the Use / Keep buttons: check_overlap), the Coverage grid.
module Api
  module V1
    class PayRatePlansController < BaseController
      def index
        authorize PayRatePlan
        plans = policy_scope(PayRatePlan).kept.includes(:periods, :locked_by).order(:name)
        render_list plans, PayRatePlanBlueprint, schemes: used_by
      end

      def show
        render_plan authorize(find_plan)
      end

      # POST /pay/rate_plans { rate_plan: {...}, lock: true }
      def create
        authorize PayRatePlan
        plan = PayRatePlans::Save.call(plan: PayRatePlan.new, params: plan_params, user: current_user, lock: lock?)
        render_plan plan, status: :created, message: saved
      end

      # POST /pay/rate_plans/check { id, rate_plan: {...} } — Priority and Coverage while editing; nothing is saved. id = the
      # plan being edited (left out for a new plan).
      def check
        authorize PayRatePlan, :show?
        render json: { data: { priority: PayRatePlans::Draft.call(params: plan_params, editing: params[:id].presence && find_plan) } }
      end

      # POST /pay/rate_plans/sample — the Standard sample plan (Use the Sample)
      def sample
        authorize PayRatePlan, :create?
        render_plan Pay::Samples.add_rate_plan(company: current_company, user: current_user), status: :created
      end

      def update
        plan = authorize find_plan
        render_plan PayRatePlans::Save.call(plan:, params: plan_params, user: current_user, lock: lock?, admin: policy(plan).admin?), message: saved
      end

      def destroy
        plan = authorize find_plan
        plan.ensure_unlocked!(admin: policy(plan).admin?)
        names = Array(used_by[plan.id])
        raise ApplicationService::Error.new("#{plan.name} is used by #{names.to_sentence}, so it cannot be deleted. Pick another rate plan for them first", code: "in_use") if names.any?

        plan.discard!
        plan.audits.create!(action: "destroy", audited_changes: { "name" => plan.name })
        head :no_content
      end

      def lock
        plan = authorize find_plan
        plan.lock!(current_user) unless plan.locked?
        render_plan plan
      end

      def unlock
        plan = authorize find_plan
        plan.unlock! if plan.locked?
        render_plan plan
      end

      # GET /pay/rate_plans/:id/coverage — 8 rows (Mon..Sun, PH) × 48 half hours: the period paying each cell.
      def coverage
        render json: { data: Pay::Coverage.call(plan: authorize(find_plan, :show?)) }
      end

      # POST /pay/rate_plans/:id/overlaps/check { used_id, other_id, keep: "used" | "other" } — Keep <used> / Use <other>.
      def check_overlap
        plan = authorize find_plan, :update?
        plan.ensure_unlocked!(admin: policy(plan).admin?)
        render_plan RatePeriods::CheckOverlap.call(owner: plan, used_id: params[:used_id], other_id: params[:other_id], keep: params[:keep], user: current_user)
      end

      private

      def find_plan = policy_scope(PayRatePlan).kept.includes(:plan_vehicle_types, :locked_by, periods: %i[ranges rates]).find(params[:id])

      def lock? = ActiveModel::Type::Boolean.new.cast(params[:lock]) || false

      def plan_params
        params.expect(rate_plan: [ :name, :description, { vehicle_type_ids: [] }, { checked_overlaps: [ %i[used_position other_position] ] },
                                   { periods: [ [ :id, :name, :col, { days: [] }, { ranges: [ %i[start_time end_time] ] },
                                                  { rates: [ %i[vehicle_type_id per_trip per_hour] ] } ] ] } ])
      end

      def saved = lock? ? "Saved and locked" : "Saved"

      # { plan_id => [scheme names] }
      def used_by
        PayScheme.kept.pluck(:pay_rate_plan_id, :name).group_by(&:first).transform_values { |v| v.map(&:last) }
      end

      # message (after a save): what the page says, with a reminder when an overlap has not been checked.
      def render_plan(plan, status: :ok, message: nil)
        data = PayRatePlanBlueprint.render_as_hash(find_plan_for(plan), view: :detail)
        render json: { data:, meta: ({ message: RatePeriods.saved_text("#{message} #{data[:name]}", data[:priority]) } if message) }.compact, status:
      end

      def find_plan_for(plan) = PayRatePlan.includes(:plan_vehicle_types, :locked_by, periods: %i[ranges rates]).find(plan.id)
    end
  end
end
