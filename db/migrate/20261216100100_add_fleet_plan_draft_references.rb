# V4-F3: what a Plan apply wrote carries its draft, so "Live changed since this draft" can say it came from Plan (and which draft).
# bus_change_notices.fleet_plan_draft_id (V4-E1) gets its foreign key and index. Foreign keys validated in the next migration.
class AddFleetPlanDraftReferences < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_reference :trip_assignments, :fleet_plan_draft, foreign_key: { on_delete: :nullify, validate: false },
                                                        index: { algorithm: :concurrently, where: "fleet_plan_draft_id IS NOT NULL" }
    add_reference :school_route_vehicle_changes, :fleet_plan_draft, foreign_key: { on_delete: :nullify, validate: false },
                                                                    index: { algorithm: :concurrently, where: "fleet_plan_draft_id IS NOT NULL" }
    add_foreign_key :bus_change_notices, :fleet_plan_drafts, on_delete: :nullify, validate: false
    add_index :bus_change_notices, :fleet_plan_draft_id, where: "fleet_plan_draft_id IS NOT NULL", algorithm: :concurrently
  end
end
