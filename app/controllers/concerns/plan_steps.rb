# Route Plans changes kept as Undo / Redo steps (V8-F1, Plans::Steps). plan_step(plan, label) { change } runs the change
# in a step; step_meta = { step: { id, plan_id, label, undone } } (step nil when the change changed nothing) for the
# response's meta. The FE may name the step itself with step_label (e.g. "Add stops to AM 1"), else the label given here.
module PlanSteps
  extend ActiveSupport::Concern

  private

  def plan_step(plan, label, permission: "update?", charge_ids: [], &)
    name = params[:step_label].to_s.squish.first(80).presence || label
    result, @plan_step = Plans::Steps.record(plan, name, user: current_user, permission:, charge_ids:, &)
    result
  end

  def step_meta = { step: @plan_step&.as_meta }
end
