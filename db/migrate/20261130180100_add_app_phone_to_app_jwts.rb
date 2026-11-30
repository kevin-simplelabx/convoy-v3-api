# Each Convoy App sign-in knows its phone (new-phone check, Face ID). Existing table: index built concurrently, foreign
# key added NOT VALID and validated in the next migration.
class AddAppPhoneToAppJwts < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_reference :app_jwts, :app_phone, index: { algorithm: :concurrently },
                                         foreign_key: { on_delete: :nullify, validate: false }
  end
end
