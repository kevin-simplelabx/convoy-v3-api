# V8-B1 Booking ID: every booking gets a Booking ID (code: opens the booking link convoy.sg/booking/CODE and adds it to the
# Convoy App) and a view-only ID for passengers (view_code: convoy.sg/view/VCODE). 8 characters from
# 23456789ABCDEFGHJKLMNPQRSTUVWXYZ, random, unique across all companies, a view-only ID never equal to any Booking ID.
# Data: old bookings get random IDs once (never worked out from the id); safe to run twice (only rows with none).
class AddCodesToBookings < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  ALPHABET = "23456789ABCDEFGHJKLMNPQRSTUVWXYZ".chars.freeze
  FORMAT = "^[2-9A-HJ-NP-Z]{8}$".freeze

  def up
    add_column :bookings, :code, :string unless column_exists?(:bookings, :code)
    add_column :bookings, :view_code, :string unless column_exists?(:bookings, :view_code)
    backfill
    %i[code view_code].each do |column|
      add_check_constraint :bookings, "#{column} IS NOT NULL", name: "bookings_#{column}_null", validate: false
      validate_check_constraint :bookings, name: "bookings_#{column}_null"
      change_column_null :bookings, column, false
      remove_check_constraint :bookings, name: "bookings_#{column}_null"
    end
    add_check_constraint :bookings, "code ~ '#{FORMAT}' AND view_code ~ '#{FORMAT}' AND code <> view_code", name: "bookings_codes", validate: false
    validate_check_constraint :bookings, name: "bookings_codes"
    add_index :bookings, :code, unique: true, algorithm: :concurrently
    add_index :bookings, :view_code, unique: true, algorithm: :concurrently
  end

  def down
    remove_index :bookings, :view_code, algorithm: :concurrently
    remove_index :bookings, :code, algorithm: :concurrently
    remove_check_constraint :bookings, name: "bookings_codes"
    remove_column :bookings, :view_code
    remove_column :bookings, :code
  end

  private

  # Both IDs of each booking with none, checked against every ID already given (both columns), 500 rows an update.
  def backfill
    taken = select_rows("SELECT code, view_code FROM bookings WHERE code IS NOT NULL").flatten.compact.to_set
    select_values("SELECT id FROM bookings WHERE code IS NULL ORDER BY id").each_slice(500) do |ids|
      rows = ids.map do |id|
        pair = Array.new(2) { fresh(taken).tap { taken << it } }
        "(#{Integer(id)}, '#{pair[0]}', '#{pair[1]}')"
      end
      safety_assured do
        execute <<~SQL.squish
          UPDATE bookings b SET code = v.code, view_code = v.view_code
          FROM (VALUES #{rows.join(', ')}) AS v(id, code, view_code) WHERE b.id = v.id AND b.code IS NULL
        SQL
      end
    end
  end

  def fresh(taken)
    loop do
      code = Array.new(8) { ALPHABET[SecureRandom.random_number(ALPHABET.size)] }.join
      return code unless taken.include?(code)
    end
  end
end
