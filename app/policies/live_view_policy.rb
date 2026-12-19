# Live Ops (V5-D1): the page goes with Ops Overview (vehicles or plans permission; a Convoy Admin reads only). Add / edit /
# delete: a company user with the page, on any view they can see (own, or shared: Q10b). Tab order and last tab are kept for
# anyone with the page.
class LiveViewPolicy < ApplicationPolicy
  PERMITTED = %i[name client_id share lock_version].freeze

  def index? = user.convoy_admin? || page?
  def show? = index?
  def board? = index?
  def run? = index?
  def clients? = index?
  def prefs? = index?
  def create? = write? && page?
  def update? = create?
  def destroy? = create?

  def permitted_attributes = PERMITTED

  private

  def page? = user.can?(:vehicles) || user.can?(:plans)

  class Scope < ApplicationPolicy::Scope
    def resolve = scope.visible_to(user)
  end
end
