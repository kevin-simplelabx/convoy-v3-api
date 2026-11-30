class ValidateDependantsDirectoryFks < ActiveRecord::Migration[8.1]
  def change
    validate_foreign_key :dependants, :directory_schools
    validate_foreign_key :dependants, :school_checks
  end
end
