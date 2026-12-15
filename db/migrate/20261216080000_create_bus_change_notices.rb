# V4-E1: a notice about a bus change on a fixed (recurring) trip, made by a Scheduler move (later also a Plan apply, V4-F3).
# One row per change: who is told (audience), what (message) and its status: pending (kept in the bell until sent, sent by
# BusChangeNoticesJob 1 hour before the first changed run), sent (by a user), auto (by Convoy), not_sent (Don't Send, or
# closed by Convoy because the run changed again / is over: closed_reason). occurrence_ids + occurrence_date = the runs
# moved on the first changed date (partitioned table, so no foreign key; Sync keeps run ids). fleet_plan_draft_id gets its foreign key with the Plan tables (V4-F3).
class CreateBusChangeNotices < ActiveRecord::Migration[8.1]
  def change
    create_table :bus_change_notices do |t|
      t.references :company, null: false, foreign_key: true, index: false
      t.string :source, null: false, default: "scheduler"
      t.references :trip, foreign_key: true
      t.references :school_route, foreign_key: true
      t.bigint :fleet_plan_draft_id
      t.string :scope, null: false, default: "one"
      t.bigint :occurrence_ids, array: true, null: false, default: []
      t.date :occurrence_date
      t.timestamptz :first_run_at, null: false
      t.date :effective_from, null: false
      t.references :from_vehicle, foreign_key: { to_table: :vehicles, on_delete: :nullify }, index: false
      t.references :to_vehicle, foreign_key: { to_table: :vehicles, on_delete: :nullify }, index: false
      t.string :audience, array: true, null: false, default: []
      t.string :title, null: false
      t.text :message, null: false
      t.string :status, null: false, default: "pending"
      t.string :closed_reason
      t.references :created_by, foreign_key: { to_table: :users, on_delete: :nullify }, index: false
      t.references :decided_by, foreign_key: { to_table: :users, on_delete: :nullify }, index: false
      t.timestamptz :decided_at
      t.timestamptz :sent_at
      t.integer :drivers_told, null: false, default: 0
      t.integer :accounts_told, null: false, default: 0
      t.timestamps
    end
    add_index :bus_change_notices, %i[company_id status first_run_at]
    # The job: pending rows due across companies.
    add_index :bus_change_notices, :first_run_at, where: "status = 'pending'", name: "index_bus_change_notices_pending_due"
    # Convoy App: is a run already covered by a sent notice (trip, from date).
    add_index :bus_change_notices, %i[trip_id effective_from], where: "status IN ('sent', 'auto')", name: "index_bus_change_notices_sent_by_trip"
    add_check_constraint :bus_change_notices, "source IN ('scheduler', 'plan')", name: "bus_change_notices_source"
    add_check_constraint :bus_change_notices, "scope IN ('one', 'later')", name: "bus_change_notices_scope"
    add_check_constraint :bus_change_notices, "status IN ('pending', 'sent', 'auto', 'not_sent')", name: "bus_change_notices_status"
    add_check_constraint :bus_change_notices, "closed_reason IS NULL OR closed_reason IN ('changed_again', 'run_over')", name: "bus_change_notices_closed_reason"
    add_check_constraint :bus_change_notices, "trip_id IS NOT NULL OR school_route_id IS NOT NULL", name: "bus_change_notices_target"
    add_check_constraint :bus_change_notices, "audience <@ ARRAY['driver', 'riders', 'parents', 'client']::varchar[]", name: "bus_change_notices_audience"
  end
end
