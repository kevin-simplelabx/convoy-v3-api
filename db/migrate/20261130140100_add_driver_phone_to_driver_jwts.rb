# Each Driver app sign-in knows its phone (Logged-in Devices: name, platform; biometric key). Existing table: index
# built concurrently, foreign key added NOT VALID and validated in the next migration.
class AddDriverPhoneToDriverJwts < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_reference :driver_jwts, :driver_phone, index: { algorithm: :concurrently },
                                               foreign_key: { on_delete: :nullify, validate: false }
  end
end
