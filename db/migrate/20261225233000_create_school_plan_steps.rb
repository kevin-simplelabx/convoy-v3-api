# V8-F1: Undo / Redo of School Bus route plans on the server. One row per change made on a plan (the last 50 kept):
# snapshot = the plan as it was before the change (swapped with the plan as it is when the step is undone / redone),
# expect_digest = the digest the plan must have for the step to apply (a change made outside the steps, e.g. a bus
# request or the Scheduler, makes it stale). permission = the policy query the change needed. routing_run_id ties a
# Run Routing / Route Again step to its background run (the FE reads the step from the run).
class CreateSchoolPlanSteps < ActiveRecord::Migration[8.1]
  def change
    create_table :school_plan_steps do |t|
      t.references :company, null: false, foreign_key: true
      t.references :school_plan, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.integer :seq, null: false
      t.string :label, null: false
      t.string :permission, null: false, default: "update?"
      t.jsonb :snapshot, null: false
      t.string :expect_digest, null: false
      t.references :user, foreign_key: { on_delete: :nullify }, index: { where: "user_id IS NOT NULL" }
      t.references :routing_run, foreign_key: { on_delete: :nullify }, index: { where: "routing_run_id IS NOT NULL" }
      t.timestamptz :at, null: false
      t.timestamptz :undone_at
    end
    add_index :school_plan_steps, %i[school_plan_id seq], unique: true
  end
end
