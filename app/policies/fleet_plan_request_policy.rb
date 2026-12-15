# Plan approvals (V4-F3): every company user sees the list; Approve / Decline only an approver of the request's kind (sb: owner,
# admin or `schools`; mgr: owner, admin, or `vehicles` + `finview`). A Convoy Admin decides nothing.
class FleetPlanRequestPolicy < ApplicationPolicy
  def approve? = write? && FleetPlan.approver_kinds(user).include?(record.kind)
  def decline? = approve?
end
