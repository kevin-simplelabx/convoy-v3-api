# Child Login (D2): a child session may open the WebSocket too (POST /app/child/cable_ticket), so a parent's Sign Out can
# close it. Index concurrently; FK and the new "exactly one sign-in" check validated next.
class AddChildSessionToCableTickets < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    add_column :cable_tickets, :child_session_id, :bigint
    add_index :cable_tickets, :child_session_id, algorithm: :concurrently
    add_foreign_key :cable_tickets, :child_sessions, on_delete: :cascade, validate: false
    add_check_constraint :cable_tickets, "num_nonnulls(driver_jwt_id, app_jwt_id, child_session_id) = 1", name: "cable_tickets_one_owner", validate: false
    remove_check_constraint :cable_tickets, name: "cable_tickets_one_sign_in"
  end

  def down
    add_check_constraint :cable_tickets, "num_nonnulls(driver_jwt_id, app_jwt_id) = 1", name: "cable_tickets_one_sign_in", validate: false
    remove_check_constraint :cable_tickets, name: "cable_tickets_one_owner"
    remove_foreign_key :cable_tickets, :child_sessions
    remove_index :cable_tickets, :child_session_id, algorithm: :concurrently
    remove_column :cable_tickets, :child_session_id
  end
end
