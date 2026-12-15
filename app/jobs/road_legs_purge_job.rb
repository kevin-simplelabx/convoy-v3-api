# Drops cached road legs older than 30 days (Roads).
class RoadLegsPurgeJob < ApplicationJob
  queue_as :background

  def perform = RoadLeg.purge
end
