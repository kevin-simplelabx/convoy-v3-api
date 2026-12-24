# Undo / Redo of School Bus route plans (V8-F1, port of Convoy OS pushHist / undo / redo, kept on the server so it is
# safe when colleagues edit the same plan). Every change made on a plan from Route Plans is a step (record / created):
# the plan's snapshot from before the change, the last SchoolPlanStep::KEEP per plan; a new change clears Redo; a
# change that changes nothing is no step. Undo / Redo take the step the FE holds: it must be the plan's next one, made
# by the same person, and the plan must still be as that step left it, else 409 stale (someone made a newer change, the
# plan was adopted / scheduled / changed by a bus request or elsewhere). Each undo / redo is audited as a normal change
# ("Undo Change bus on AM 1"). Adopt, Cancel Schedule and changes written from bus requests clear the steps (clear).
module Plans
  module Steps
    module_function

    GONE = "This change can no longer be undone. The plan was adopted, scheduled or changed by a bus request since".freeze

    # Wraps a change (the block) in a step. Returns [block result, step or nil].
    def record(plan, label, user:, permission: "update?", routing_run: nil, charge_ids: [])
      SchoolPlan.transaction do
        plan.lock!
        before = Snapshot.take(plan, charge_ids:)
        result = yield
        plan.reload
        after = Snapshot.take(plan, charge_ids:)
        next [ result, nil ] if Snapshot.canonical(before) == Snapshot.canonical(after)

        [ result, write(plan, before, after, label:, user:, permission:, routing_run:) ]
      end
    end

    # A plan just made (Run Routing, Draw Routes): undoing it deletes (discards) it.
    def created(plan, label, user:, routing_run: nil)
      SchoolPlan.transaction do
        plan.lock!
        after = Snapshot.take(plan)
        write(plan, after.merge("plan" => after["plan"].merge("discarded" => true)), after, label:, user:, permission: "update?", routing_run:)
      end
    end

    def undo(plan, step_id, user:) = apply(plan, step_id, user:, forward: false)
    def redo(plan, step_id, user:) = apply(plan, step_id, user:, forward: true)

    # Adopt, Cancel Schedule, bus requests: what came before cannot be undone here.
    def clear(*plans)
      ids = plans.compact.map(&:id)
      SchoolPlanStep.where(school_plan_id: ids).delete_all if ids.any?
    end

    # The step the FE holds, checked: 409 stale when it is not the plan's next one, not the user's, or the plan changed.
    def find(plan, step_id, user:, forward:)
      step = plan.steps.find_by(id: step_id)
      raise stale(GONE, "gone") unless step

      top = forward ? plan.steps.undone.first : plan.steps.active.last
      if step.undone? != forward || top != step
        newer = plan.steps.where("seq > ?", step.seq).active.last || top
        by = newer&.user&.shown_name
        raise stale(by && newer.user_id != user.id ? "#{by} changed this plan after this step. Reload to see the latest" : "Undo or redo the latest change first", "newer",
                    by:, at: newer&.at)
      end
      raise stale("Only #{step.user&.shown_name || 'the person who made this change'} can undo it", "not_yours") if step.user_id != user.id

      step
    end

    def apply(plan, step_id, user:, forward:)
      SchoolPlan.transaction do
        plan.lock!
        step = find(plan, step_id, user:, forward:)
        ids = Snapshot.charge_ids(step.snapshot)
        now = Snapshot.take(plan, charge_ids: ids)
        raise stale("This plan was changed since, so the change cannot be #{forward ? 'redone' : 'undone'}. Reload to see the latest", "changed") if Snapshot.digest(now) != step.expect_digest

        Snapshot.restore(plan, step.snapshot, now:, comment: "#{forward ? 'Redo' : 'Undo'} #{step.label}")
        step.update!(snapshot: now, expect_digest: Snapshot.digest(Snapshot.take(plan.reload, charge_ids: ids)), undone_at: forward ? nil : Time.current)
        step
      end
    end

    def write(plan, before, after, label:, user:, permission:, routing_run:)
      plan.steps.undone.delete_all
      seq = plan.steps.maximum(:seq).to_i + 1
      step = plan.steps.create!(seq:, label: label.to_s.first(120), permission:, snapshot: before, expect_digest: Snapshot.digest(after), user:, routing_run:,
                                at: Time.current, company_id: plan.company_id)
      plan.steps.where(seq: ..(seq - SchoolPlanStep::KEEP)).delete_all
      step
    end

    def stale(message, reason, **details) = ApplicationService::Conflict.new(message, code: "stale", details: details.merge(reason:).compact)
  end
end
