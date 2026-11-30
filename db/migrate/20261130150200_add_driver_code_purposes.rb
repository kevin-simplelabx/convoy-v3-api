# Change Mobile Number (email code, new-number code) and Delete Account codes.
class AddDriverCodePurposes < ActiveRecord::Migration[8.1]
  PURPOSES = %w[sign_in new_device reset_password verify_email confirm change_mobile_email change_mobile delete_account].freeze

  def up
    safety_assured do
      remove_check_constraint :driver_codes, name: "driver_codes_purpose"
      add_check_constraint :driver_codes, "purpose IN (#{PURPOSES.map { "'#{it}'" }.join(', ')})", name: "driver_codes_purpose"
    end
  end

  def down
    safety_assured do
      remove_check_constraint :driver_codes, name: "driver_codes_purpose"
      add_check_constraint :driver_codes, "purpose IN ('sign_in', 'new_device', 'reset_password', 'verify_email', 'confirm')", name: "driver_codes_purpose"
    end
  end
end
