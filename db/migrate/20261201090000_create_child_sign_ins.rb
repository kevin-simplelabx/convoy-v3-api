# Convoy App Child Login (WIP D2): a parent shows a QR, the child's phone scans it and gets a child session.
# child_sign_in_codes: a code a parent made for one child (2 minutes, single use; only its HMAC is stored; a new code
#   cancels the child's older open code).
# child_sessions: the child signed in on one phone (no expiry): one phone per child, one child per phone. Only the token's
#   SHA-256 is stored. pass_id + pass_secret (Active Record encryption) = the rotating boarding pass key (TOTP-style, Q4).
class CreateChildSignIns < ActiveRecord::Migration[8.1]
  def change
    create_table :child_sign_in_codes do |t|
      t.references :dependant, null: false, foreign_key: { on_delete: :cascade }
      t.references :household_member, foreign_key: { on_delete: :nullify }
      t.string :code_digest, null: false
      t.datetime :expires_at, null: false
      t.datetime :used_at
      t.datetime :cancelled_at
      t.timestamps
    end
    add_index :child_sign_in_codes, :code_digest, unique: true
    add_index :child_sign_in_codes, :dependant_id, unique: true, where: "used_at IS NULL AND cancelled_at IS NULL",
                                                   name: "index_child_sign_in_codes_one_open"

    create_table :child_sessions do |t|
      t.references :dependant, null: false, foreign_key: { on_delete: :cascade }, index: { unique: true }
      t.references :signed_in_by, foreign_key: { to_table: :household_members, on_delete: :nullify }
      t.string :signed_in_by_name, null: false
      t.string :token_digest, null: false
      t.string :device_digest, null: false
      t.string :device_name
      t.string :platform
      t.string :pass_id, null: false
      t.text :pass_secret, null: false
      t.datetime :last_used_at
      t.timestamps
    end
    add_index :child_sessions, :token_digest, unique: true
    add_index :child_sessions, :device_digest, unique: true
    add_index :child_sessions, :pass_id, unique: true
    add_check_constraint :child_sessions, "platform IN ('ios', 'android')", name: "child_sessions_platform"
  end
end
