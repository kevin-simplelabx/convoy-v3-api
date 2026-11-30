class ValidateAppJwtsAppPhoneFk < ActiveRecord::Migration[8.1]
  def change
    validate_foreign_key :app_jwts, :app_phones
    validate_check_constraint :app_sign_in_codes, name: "app_sign_in_codes_purpose"
  end
end
