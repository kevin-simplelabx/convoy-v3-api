# Plan board (V4-F2): read by every company user, a Convoy Admin included (Live, nothing is changed here).
class FleetPlanBoardPolicy < ApplicationPolicy
  def fit? = show?
end
