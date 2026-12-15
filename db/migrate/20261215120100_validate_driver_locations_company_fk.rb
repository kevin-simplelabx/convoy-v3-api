class ValidateDriverLocationsCompanyFk < ActiveRecord::Migration[8.1]
  def change
    validate_foreign_key :driver_locations, :companies
  end
end
