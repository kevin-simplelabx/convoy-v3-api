# V8-F1: Delete Plan keeps the plan (discarded) so Undo can bring it back; Run Routing / Draw Routes undone discard
# the new plan. Discarded plans are purged after Plans::Purge::KEEP (SchoolPlansPurgeJob).
class AddDiscardedAtToSchoolPlans < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_column :school_plans, :discarded_at, :timestamptz, if_not_exists: true
    add_index :school_plans, :discarded_at, where: "discarded_at IS NOT NULL", algorithm: :concurrently, if_not_exists: true
  end
end
