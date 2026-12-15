# Plan drafts (V4-F3): every company user reads; starting, changing and applying a draft follows the Scheduler (write?: any
# company user, a Convoy Admin reads only). Whether a change is written at Apply or waits for approval is decided per item
# (FleetPlan.approver_kinds), not here.
class FleetPlanDraftPolicy < ApplicationPolicy
  def move? = write?
  def driver? = write?
  def review? = write?
  def apply? = write?
  def live_changes? = show?
  def compare? = show?
end
