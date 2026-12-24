class SchedulerPolicy < ApplicationPolicy
  def trip_search? = user.convoy_admin? || user.can?(:vehicles)
end
