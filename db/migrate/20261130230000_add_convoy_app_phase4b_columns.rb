# Convoy App Phase 4b (D1), columns on existing tables (indexes concurrently, FKs validated next):
# school_rider_absences.app_account_id: the adult who set Bus Not Required in the app (null = office / seed).
# stop_photo_submissions.app_account_id: the adult who sent the stop photo from the app (one batch waiting per Family).
class AddConvoyAppPhase4bColumns < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_column :school_rider_absences, :app_account_id, :bigint
    add_index :school_rider_absences, :app_account_id, algorithm: :concurrently
    add_foreign_key :school_rider_absences, :app_accounts, on_delete: :nullify, validate: false

    add_column :stop_photo_submissions, :app_account_id, :bigint
    add_index :stop_photo_submissions, :app_account_id, algorithm: :concurrently
    add_foreign_key :stop_photo_submissions, :app_accounts, on_delete: :nullify, validate: false
  end
end
