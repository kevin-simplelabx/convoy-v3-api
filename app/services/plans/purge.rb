# Deleted (discarded) draft plans are removed for good after KEEP, with their routes and all that hangs on them
# (Plans::DropRoute; a route whose runs are history stays, and so does its plan). Daily, per company (SchoolPlansPurgeJob).
module Plans
  class Purge < ApplicationService
    KEEP = 7.days

    def call
      SchoolPlan.discarded.where(discarded_at: ...KEEP.ago).where(in_use: false).find_each do |plan|
        SchoolPlan.transaction do
          DropRoute.call(plan.routes.to_a)
          plan.reload.destroy!
        end
      rescue ApplicationService::Error => e # held runs
        Rails.logger.info("Plans::Purge kept plan #{plan.id}: #{e.message}")
      end
    end
  end
end
