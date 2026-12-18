# Map lookups (postal code, place search): any signed-in user, a Convoy Admin too (nothing is changed).
class GeoPolicy < ApplicationPolicy
  def postal? = true
  def search? = true
  def reverse? = true
end
