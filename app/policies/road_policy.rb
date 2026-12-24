# Road time for the trip form (V8-C3): any signed-in user, a Convoy Admin too (nothing is changed). The paid / limited part is
# the rack-attack throttle on POST /roads/estimate.
class RoadPolicy < ApplicationPolicy
  def estimate? = true
end
