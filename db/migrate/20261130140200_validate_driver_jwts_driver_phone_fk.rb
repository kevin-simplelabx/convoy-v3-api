class ValidateDriverJwtsDriverPhoneFk < ActiveRecord::Migration[8.1]
  def change
    validate_foreign_key :driver_jwts, :driver_phones
  end
end
