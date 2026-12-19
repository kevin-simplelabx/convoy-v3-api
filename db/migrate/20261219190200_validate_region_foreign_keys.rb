# Validates the foreign keys added by AddRegionForeignKeys.
class ValidateRegionForeignKeys < ActiveRecord::Migration[8.1]
  def change
    validate_foreign_key :companies, column: :country
    validate_foreign_key :driver_accounts, column: :country
  end
end
