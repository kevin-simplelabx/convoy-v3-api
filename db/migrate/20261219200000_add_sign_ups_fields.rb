# V5-A4 Convoy Admin Sign-ups: a driver account Convoy suspended (reason required, who and when), and per company the
# moment it started using Convoy (first ended run) and its UEN (unique when set).
class AddSignUpsFields < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_column :driver_accounts, :suspended_at, :timestamptz
    add_column :driver_accounts, :suspended_reason, :string, limit: 300
    add_column :driver_accounts, :suspended_by_id, :bigint
    add_index :driver_accounts, :suspended_by_id, where: "suspended_by_id IS NOT NULL", algorithm: :concurrently
    # Sign-ups list: newest first.
    add_index :driver_accounts, %i[created_at id], algorithm: :concurrently
    add_foreign_key :driver_accounts, :users, column: :suspended_by_id, on_delete: :nullify, validate: false
    add_check_constraint :driver_accounts, "(suspended_at IS NULL) = (suspended_reason IS NULL)",
                         name: "driver_accounts_suspended_reason", validate: false

    add_column :companies, :activated_at, :timestamptz
    add_column :companies, :uen, :string, limit: 20
    add_index :companies, :uen, unique: true, where: "uen IS NOT NULL", algorithm: :concurrently
  end
end
