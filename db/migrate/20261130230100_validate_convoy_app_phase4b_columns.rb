# Validates the foreign keys added by AddConvoyAppPhase4bColumns.
class ValidateConvoyAppPhase4bColumns < ActiveRecord::Migration[8.1]
  def change
    validate_foreign_key :school_rider_absences, :app_accounts
    validate_foreign_key :stop_photo_submissions, :app_accounts
  end
end
