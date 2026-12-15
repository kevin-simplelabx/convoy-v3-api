# V4-F3: Plan drafts, approvals and the versions an apply saves (V4-F4 adds their endpoints).
#   fleet_plan_drafts: a named set of changes over Live that takes effect on a date (status draft | applied; lock_version for two
#     people on one draft).
#   fleet_plan_draft_items: one row per fixed item of the draft's base (Live on effective_from when the draft was started, or when a
#     Live change was reviewed: based_at). `moved` + vehicle_id = where the draft puts it (vehicle_id null = Unassigned); not moved =
#     it follows Live. live_decision = the last review of a Live change (keep | take | added | noted).
#   fleet_plan_draft_drivers: a bus's default driver from effective_from in the draft (driver_id null = no default driver).
#   fleet_plan_requests: a change the person applying may not approve (kind sb = a School Bus route, mgr = any other fixed trip);
#     the item stays on its bus until approved.
#   fleet_plan_versions (+ _items, _drivers): a snapshot of the plan (rows, so they can be queried).
class CreateFleetPlanDrafts < ActiveRecord::Migration[8.1]
  def change
    create_table :fleet_plan_drafts do |t|
      t.references :company, null: false, foreign_key: true, index: false
      t.string :name, null: false
      t.date :effective_from, null: false
      t.text :note
      t.string :status, null: false, default: "draft"
      t.references :created_by, foreign_key: { to_table: :users, on_delete: :nullify }, index: false
      t.references :applied_by, foreign_key: { to_table: :users, on_delete: :nullify }, index: false
      t.timestamptz :applied_at
      t.integer :lock_version, null: false, default: 0
      t.timestamps
    end
    add_index :fleet_plan_drafts, %i[company_id status effective_from]
    add_check_constraint :fleet_plan_drafts, "status IN ('draft', 'applied')", name: "fleet_plan_drafts_status"
    add_check_constraint :fleet_plan_drafts, "status = 'draft' OR applied_at IS NOT NULL", name: "fleet_plan_drafts_applied_at"

    create_table :fleet_plan_draft_items do |t|
      t.references :company, null: false, foreign_key: true, index: false
      t.references :fleet_plan_draft, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :item_key, null: false
      t.references :base_vehicle, foreign_key: { to_table: :vehicles }, index: false
      t.timestamptz :based_at, null: false
      t.boolean :moved, null: false, default: false
      t.references :vehicle, foreign_key: true, index: false
      t.string :live_decision
      t.timestamps
    end
    add_index :fleet_plan_draft_items, %i[fleet_plan_draft_id item_key], unique: true
    add_index :fleet_plan_draft_items, :company_id
    add_check_constraint :fleet_plan_draft_items, "live_decision IS NULL OR live_decision IN ('keep', 'take', 'added', 'noted')", name: "fleet_plan_draft_items_live_decision"
    add_check_constraint :fleet_plan_draft_items, "moved OR vehicle_id IS NULL", name: "fleet_plan_draft_items_vehicle_when_moved"

    create_table :fleet_plan_draft_drivers do |t|
      t.references :company, null: false, foreign_key: true, index: false
      t.references :fleet_plan_draft, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :vehicle, null: false, foreign_key: true, index: false
      t.references :driver, foreign_key: true, index: false
      t.timestamps
    end
    add_index :fleet_plan_draft_drivers, %i[fleet_plan_draft_id vehicle_id], unique: true
    add_index :fleet_plan_draft_drivers, :company_id

    create_table :fleet_plan_requests do |t|
      t.references :company, null: false, foreign_key: true, index: false
      t.references :fleet_plan_draft, null: false, foreign_key: true
      t.string :item_key, null: false
      t.references :trip, foreign_key: true
      t.references :school_route, foreign_key: true
      t.string :title, null: false
      t.string :kind, null: false
      t.references :from_vehicle, foreign_key: { to_table: :vehicles }, index: false
      t.references :to_vehicle, foreign_key: { to_table: :vehicles }, index: false
      t.date :effective_from, null: false
      t.decimal :pay_amount, precision: 12, scale: 2
      t.string :pay_basis
      t.string :status, null: false, default: "pending"
      t.references :created_by, foreign_key: { to_table: :users, on_delete: :nullify }, index: false
      t.references :decided_by, foreign_key: { to_table: :users, on_delete: :nullify }, index: false
      t.timestamptz :decided_at
      t.text :note
      t.timestamps
    end
    add_index :fleet_plan_requests, %i[company_id status kind]
    add_index :fleet_plan_requests, %i[company_id item_key], where: "status = 'pending'", name: "index_fleet_plan_requests_pending_by_item"
    add_check_constraint :fleet_plan_requests, "kind IN ('sb', 'mgr')", name: "fleet_plan_requests_kind"
    add_check_constraint :fleet_plan_requests, "status IN ('pending', 'approved', 'declined')", name: "fleet_plan_requests_status"
    add_check_constraint :fleet_plan_requests, "pay_basis IS NULL OR pay_basis IN ('run', 'day', 'month')", name: "fleet_plan_requests_pay_basis"
    add_check_constraint :fleet_plan_requests, "pay_amount IS NULL OR pay_amount >= 0", name: "fleet_plan_requests_pay_amount"
    add_check_constraint :fleet_plan_requests, "trip_id IS NOT NULL OR school_route_id IS NOT NULL", name: "fleet_plan_requests_target"

    create_table :fleet_plan_versions do |t|
      t.references :company, null: false, foreign_key: true, index: false
      t.string :name, null: false
      t.date :date, null: false
      t.boolean :auto, null: false, default: false
      t.references :fleet_plan_draft, foreign_key: { on_delete: :nullify }
      t.references :created_by, foreign_key: { to_table: :users, on_delete: :nullify }, index: false
      t.timestamps
    end
    add_index :fleet_plan_versions, %i[company_id created_at]

    create_table :fleet_plan_version_items do |t|
      t.references :company, null: false, foreign_key: true, index: false
      t.references :fleet_plan_version, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :item_key, null: false
      t.string :title, null: false
      t.string :kind, null: false
      t.integer :starts
      t.integer :ends
      t.references :vehicle, foreign_key: true, index: false
      t.decimal :monthly_price, precision: 12, scale: 2, null: false, default: 0
      t.integer :pax
      t.timestamps
    end
    add_index :fleet_plan_version_items, %i[fleet_plan_version_id item_key], unique: true
    add_index :fleet_plan_version_items, :company_id

    create_table :fleet_plan_version_drivers do |t|
      t.references :company, null: false, foreign_key: true, index: false
      t.references :fleet_plan_version, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :vehicle, null: false, foreign_key: true, index: false
      t.references :driver, foreign_key: true, index: false
      t.timestamps
    end
    add_index :fleet_plan_version_drivers, %i[fleet_plan_version_id vehicle_id], unique: true
    add_index :fleet_plan_version_drivers, :company_id
  end
end
