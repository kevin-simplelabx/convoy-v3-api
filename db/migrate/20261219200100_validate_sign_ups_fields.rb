# Validates the foreign key and CHECK added by AddSignUpsFields, and sets companies.activated_at from each company's
# first completed run (no company has a suspended driver account or a UEN yet).
class ValidateSignUpsFields < ActiveRecord::Migration[8.1]
  def up
    validate_foreign_key :driver_accounts, column: :suspended_by_id
    validate_check_constraint :driver_accounts, name: "driver_accounts_suspended_reason"

    # Small table (one row per company); the scan of completed runs happens once.
    safety_assured do
      execute <<~SQL.squish
        UPDATE companies SET activated_at = first.at
        FROM (SELECT company_id, MIN(COALESCE(ended_at, ends_at)) AS at FROM trip_occurrences
              WHERE status = 'completed' GROUP BY company_id) first
        WHERE companies.id = first.company_id AND companies.activated_at IS NULL
      SQL
    end
  end

  def down
    # Nothing to undo: the columns go with AddSignUpsFields.
  end
end
