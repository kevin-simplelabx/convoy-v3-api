# Driver Time Off (V5-B1): any company user may add, edit, delete and Keep from the Scheduler (Convoy Admin views only).
class DriverTimeOffPolicy < ApplicationPolicy
  def keep? = write?
end
