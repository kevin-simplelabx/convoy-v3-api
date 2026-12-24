# Company Dashboard: seen with the dash permission (Convoy Admin: view only). Each card also checks its own permission
# (Dashboard::View). View As a role needs the Users permission too; saving a role's start is not for Convoy Admin.
class DashboardPolicy < ApplicationPolicy
  def show? = user.convoy_admin? || user.can?(:dash)
  def roles? = show? && Dashboard::View.may_view_as?(user)
  def manage_roles? = roles? && !user.convoy_admin?
end
