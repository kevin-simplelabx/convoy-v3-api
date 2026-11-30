# Convoy App log-in (V2 prototype 28/11/2026, tasks A1–A4): password (email log-in), the phones an account has used
# (new-phone code, Face ID key per phone) and the new code purposes.
# - app_accounts.encrypted_password / password_set_at: Devise hash; set only with a personal email on the account.
# - app_phones: one row per account and app device id (SHA-256 only), Face ID public key + one challenge.
# - app_sign_in_codes.purpose: login, sign_up, new_device, work, reset, confirm, change (was sign_in, verify).
class AddAppPasswordsAndPhones < ActiveRecord::Migration[8.1]
  def up
    add_column :app_accounts, :encrypted_password, :string, null: false, default: ""
    add_column :app_accounts, :password_set_at, :timestamptz

    create_table :app_phones do |t|
      t.references :app_account, null: false, index: false, foreign_key: { on_delete: :cascade }
      t.string :device_digest, null: false
      t.string :name
      t.string :platform
      t.timestamptz :last_signed_in_at
      t.text :biometric_public_key
      t.timestamptz :biometric_enabled_at
      t.string :challenge_digest
      t.timestamptz :challenge_expires_at
      t.timestamps
      t.index %i[app_account_id device_digest], unique: true
      t.index :device_digest, where: "biometric_public_key IS NOT NULL", name: "index_app_phones_biometric"
    end
    add_check_constraint :app_phones, "platform IN ('ios', 'android')", name: "app_phones_platform"

    add_column :app_jwts, :sign_in_method, :string

    # safety_assured: codes live 10 minutes and there are no real users yet (30/11/2026); old purposes are dropped.
    safety_assured { execute "DELETE FROM app_sign_in_codes" }
    change_column_default :app_sign_in_codes, :purpose, from: "sign_in", to: nil
    add_check_constraint :app_sign_in_codes,
                         "purpose IN ('login', 'sign_up', 'new_device', 'work', 'reset', 'confirm', 'change')",
                         name: "app_sign_in_codes_purpose", validate: false
  end

  def down
    remove_check_constraint :app_sign_in_codes, name: "app_sign_in_codes_purpose"
    change_column_default :app_sign_in_codes, :purpose, from: nil, to: "sign_in"
    remove_column :app_jwts, :sign_in_method
    drop_table :app_phones
    remove_column :app_accounts, :password_set_at
    remove_column :app_accounts, :encrypted_password
  end
end
