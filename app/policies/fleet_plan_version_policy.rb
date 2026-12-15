# Plan Version History (V4-F4): every company user reads (a Convoy Admin too); Save Version of Live follows the Scheduler (any
# company user; a Convoy Admin views only). Versions are never edited or deleted.
class FleetPlanVersionPolicy < ApplicationPolicy
  def compare? = show?
end
