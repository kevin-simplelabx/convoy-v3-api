class ValidateFleetPlanDraftForeignKeys < ActiveRecord::Migration[8.1]
  def change
    validate_foreign_key :trip_assignments, :fleet_plan_drafts
    validate_foreign_key :school_route_vehicle_changes, :fleet_plan_drafts
    validate_foreign_key :bus_change_notices, :fleet_plan_drafts
  end
end
