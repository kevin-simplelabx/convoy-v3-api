# Plan (V4-F1): read by every company user, changed like the Scheduler (any company user; a Convoy Admin views only).
# Vehicle Financials is not needed: these are planning figures, not the accounts.
class FleetPlanVehicleGoalPolicy < ApplicationPolicy
  # Drag a bus column: the manual bus order, shared by the company (V4-F4).
  def order? = write?
end
