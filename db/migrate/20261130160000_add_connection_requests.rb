# Connection requests (A12): an invitation lasts 48 hours (expires_at) and is declined by itself after that (expired_at
# says it was the clock, not the driver); requested_by is the office user who sent it. Bell lines can belong to the
# driver's account (Welcome) and need no company; companies get a verified flag (A13) and a website.
class AddConnectionRequests < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    %i[drivers operator_drivers].each do |table|
      add_column table, :expires_at, :datetime
      add_column table, :expired_at, :datetime
      add_reference table, :requested_by, index: { algorithm: :concurrently }
      add_foreign_key table, :users, column: :requested_by_id, on_delete: :nullify, validate: false
      validate_foreign_key table, :users, column: :requested_by_id
      add_index table, :expires_at, where: "status = 'pending' AND discarded_at IS NULL", algorithm: :concurrently, name: "index_#{table}_pending_expires_at"
    end

    add_column :companies, :verified_at, :datetime
    add_column :companies, :website, :string

    safety_assured do
      change_column_null :driver_notifications, :company_id, true
      add_column :driver_notifications, :driver_account_id, :bigint
      add_foreign_key :driver_notifications, :driver_accounts, on_delete: :cascade, validate: false
      remove_check_constraint :driver_notifications, name: "driver_notifications_one_driver"
      add_check_constraint :driver_notifications, "num_nonnulls(driver_id, operator_driver_id, driver_account_id) = 1", name: "driver_notifications_one_driver", validate: false
    end
    add_index :driver_notifications, %i[driver_account_id created_at], where: "driver_account_id IS NOT NULL", algorithm: :concurrently
    validate_foreign_key :driver_notifications, :driver_accounts
    validate_check_constraint :driver_notifications, name: "driver_notifications_one_driver"

    # Pending invitations that exist today: 48 hours from now.
    safety_assured do
      execute "UPDATE drivers SET expires_at = NOW() + interval '48 hours' WHERE status = 'pending' AND discarded_at IS NULL AND expires_at IS NULL"
      execute "UPDATE operator_drivers SET expires_at = NOW() + interval '48 hours' WHERE status = 'pending' AND discarded_at IS NULL AND expires_at IS NULL"
    end
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
