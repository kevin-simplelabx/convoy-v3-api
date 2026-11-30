# Driver app account security (V2 prototype 24/11/2026, tasks A6, A7, A9, A11).
# - driver_codes replaces driver_sign_in_codes: one table for every 6-digit code (sign in by SMS, new-device email code,
#   forgot password, verify email, "Confirm it's you" before turning on biometric log-in), all 30 minutes / 5 tries.
# - driver_phones: each phone an account has signed in on (the app's own device id, digest only), so a sign-in from an
#   unknown phone asks for an email code, and the biometric log-in key stays with the phone across sign-ins elsewhere.
class CreateDriverCodesAndPhones < ActiveRecord::Migration[8.1]
  def up
    create_table :driver_codes do |t|
      t.string :purpose, null: false
      t.string :target, null: false
      t.references :driver_account, foreign_key: { on_delete: :cascade }
      t.string :code_digest, null: false
      t.timestamptz :expires_at, null: false
      t.integer :attempts, null: false, default: 0
      t.timestamptz :used_at
      t.string :ip
      t.timestamps
      t.index %i[target purpose created_at]
    end
    add_check_constraint :driver_codes, "purpose IN ('sign_in', 'new_device', 'reset_password', 'verify_email', 'confirm')",
                         name: "driver_codes_purpose"

    # safety_assured: codes live 10 minutes and there are no real users yet (30/11/2026); nothing to keep.
    safety_assured { drop_table :driver_sign_in_codes }

    create_table :driver_phones do |t|
      t.references :driver_account, null: false, index: false, foreign_key: { on_delete: :cascade }
      t.string :device_digest, null: false
      t.string :name
      t.string :platform
      t.string :country
      t.timestamptz :last_signed_in_at
      t.text :biometric_public_key
      t.timestamptz :biometric_enabled_at
      t.string :challenge_digest
      t.timestamptz :challenge_expires_at
      t.timestamps
      t.index %i[driver_account_id device_digest], unique: true
    end
    add_check_constraint :driver_phones, "platform IN ('ios', 'android')", name: "driver_phones_platform"

    add_column :driver_accounts, :country, :string
    add_column :driver_accounts, :email_verified_at, :timestamptz
    add_column :driver_jwts, :sign_in_method, :string
    add_column :driver_jwts, :country, :string
  end

  def down
    remove_column :driver_jwts, :country
    remove_column :driver_jwts, :sign_in_method
    remove_column :driver_accounts, :email_verified_at
    remove_column :driver_accounts, :country
    drop_table :driver_phones
    create_table :driver_sign_in_codes do |t|
      t.string :phone, null: false
      t.string :code_digest, null: false
      t.datetime :expires_at, null: false
      t.integer :attempts, null: false, default: 0
      t.datetime :used_at
      t.string :ip
      t.timestamps
      t.index %i[phone created_at]
    end
    drop_table :driver_codes
  end
end
