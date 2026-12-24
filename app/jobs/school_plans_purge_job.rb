# Every night: route plans deleted more than Plans::Purge::KEEP ago are removed for good, for every company (V8-F1).
class SchoolPlansPurgeJob < ApplicationJob
  queue_as :default

  def perform
    Company.find_each do |c|
      ActsAsTenant.with_tenant(c) { Plans::Purge.call }
    end
  end
end
