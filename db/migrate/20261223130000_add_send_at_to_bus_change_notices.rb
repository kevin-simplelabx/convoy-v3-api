# V7-B1: send_at = the full hour a pending notice goes out (null = Keep Pending); closed_reason gains moved_back.
class AddSendAtToBusChangeNotices < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    add_column :bus_change_notices, :send_at, :timestamptz
    add_index :bus_change_notices, :send_at, where: "status = 'pending' AND send_at IS NOT NULL",
              name: "index_bus_change_notices_pending_send_at", algorithm: :concurrently
    closed_reasons(%w[changed_again run_over moved_back])
  end

  def down
    closed_reasons(%w[changed_again run_over])
    remove_index :bus_change_notices, name: "index_bus_change_notices_pending_send_at", algorithm: :concurrently
    remove_column :bus_change_notices, :send_at
  end

  private

  def closed_reasons(values)
    remove_check_constraint :bus_change_notices, name: "bus_change_notices_closed_reason"
    add_check_constraint :bus_change_notices, "closed_reason IS NULL OR closed_reason IN (#{values.map { "'#{it}'" }.join(', ')})",
                         name: "bus_change_notices_closed_reason", validate: false
    validate_check_constraint :bus_change_notices, name: "bus_change_notices_closed_reason"
  end
end
