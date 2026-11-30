class AddDeletionAndLicenceCapture < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    # Delete Account: the 30-day grace starts here; a sign-in before the purge job runs cancels it.
    add_column :driver_accounts, :deletion_requested_at, :timestamptz
    add_index :driver_accounts, :deletion_requested_at, where: "deletion_requested_at IS NOT NULL",
                                                         name: "index_driver_accounts_on_deletion_requested", algorithm: :concurrently
    # Licence capture: physical card (front + back) or Singpass digital card (one screenshot), and when it was submitted.
    add_column :driver_licences, :card_version, :string
    add_column :driver_licences, :captured_at, :timestamptz
  end
end
