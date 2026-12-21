# Validates the foreign key added by AddSetByToDriverPaySchemes.
class ValidateDriverPaySchemesSetBy < ActiveRecord::Migration[8.1]
  def change
    validate_foreign_key :driver_pay_schemes, column: :set_by_id
  end
end
