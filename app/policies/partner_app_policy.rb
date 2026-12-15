# Any signed-in user reads Partner Apps (trip form); only Convoy Admin changes them.
class PartnerAppPolicy < ApplicationPolicy
  def index? = true
  def create? = user.convoy_admin?
  def update? = create?
  def destroy? = create?
end
