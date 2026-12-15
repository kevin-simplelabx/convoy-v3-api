# HR (driver pay): seen and changed with the hr permission (HR & Driver Pay). Unlock (rate plans, pay schemes,
# bonuses) and Reopen Month need an Admin: admin / Super Admin or the Users permission. Convoy Admin: view only.
class PayPolicy < ApplicationPolicy
  def index? = user.convoy_admin? || user.can?(:hr)
  def show? = index?
  def create? = permitted?(:hr)
  def update? = permitted?(:hr)
  def destroy? = permitted?(:hr)
  def lock? = permitted?(:hr)
  def unlock? = admin?
  def reopen? = admin?

  def admin? = write? && (user.admin? || user.owner? || user.can?(:users))
end
