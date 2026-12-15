# V4-C3: Convoy OS users may open the WebSocket too (POST /cable_ticket), so signing out closes it. Index concurrently;
# FK and the new "exactly one sign-in" check validated next.
class AddAllowlistedJwtToCableTickets < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    add_column :cable_tickets, :allowlisted_jwt_id, :bigint
    add_index :cable_tickets, :allowlisted_jwt_id, algorithm: :concurrently
    add_foreign_key :cable_tickets, :allowlisted_jwts, on_delete: :cascade, validate: false
    add_check_constraint :cable_tickets, "num_nonnulls(driver_jwt_id, app_jwt_id, child_session_id, allowlisted_jwt_id) = 1", name: "cable_tickets_one_owner_v2", validate: false
    remove_check_constraint :cable_tickets, name: "cable_tickets_one_owner"
  end

  def down
    add_check_constraint :cable_tickets, "num_nonnulls(driver_jwt_id, app_jwt_id, child_session_id) = 1", name: "cable_tickets_one_owner", validate: false
    remove_check_constraint :cable_tickets, name: "cable_tickets_one_owner_v2"
    remove_foreign_key :cable_tickets, :allowlisted_jwts
    remove_index :cable_tickets, :allowlisted_jwt_id, algorithm: :concurrently
    remove_column :cable_tickets, :allowlisted_jwt_id
  end
end
