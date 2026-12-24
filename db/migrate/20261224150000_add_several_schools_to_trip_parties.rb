# V7-G2: School Run with several schools (uses V7-R1 trip_parties).
# - trip_parties: each school row has its own calendar and Charge for No School Days (used with 2+ schools; one school
#   keeps the trip's calendar_id / charge_no_school_days), and share_value = its part of the Client Price when 2+ rows are
#   billed (R1-4). trips.payer_split_by says whether the shares are amounts or percents.
# - trip_stops / trip_stop_students point at the school row they belong to (nullified when the school leaves the trip).
# - client_invoice_line_runs.split_share: the run was billed as one party's share of a split. A run billed whole (one
#   billed party at the time) stays with that party when the trip later splits (R1-6).
# - Data: a sub-contracted School Run's End Customer row is its school, so it becomes role school.
class AddSeveralSchoolsToTripParties < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    transaction do
      add_column :trips, :payer_split_by, :string
      add_check_constraint :trips, "payer_split_by IS NULL OR payer_split_by IN ('amount', 'percent')", name: "trips_payer_split_by", validate: false

      add_column :trip_parties, :share_value, :decimal, precision: 12, scale: 2
      add_column :trip_parties, :calendar_id, :bigint
      add_column :trip_parties, :charge_no_school_days, :boolean, null: false, default: true
      add_check_constraint :trip_parties, "share_value IS NULL OR share_value > 0", name: "trip_parties_share_value", validate: false
      add_foreign_key :trip_parties, :calendars, validate: false

      add_column :trip_stops, :trip_party_id, :bigint
      add_column :trip_stop_students, :trip_party_id, :bigint
      add_foreign_key :trip_stops, :trip_parties, on_delete: :nullify, validate: false
      add_foreign_key :trip_stop_students, :trip_parties, on_delete: :nullify, validate: false

      add_column :client_invoice_line_runs, :split_share, :boolean, null: false, default: false

      safety_assured do
        # Small table, nothing released: the data step runs here (no row is both, the (trip, client) key is unchanged).
        execute <<~SQL.squish
          UPDATE trip_parties p SET role = 'school', updated_at = now()
          FROM trips t WHERE t.id = p.trip_id AND t.kind = 'school_run' AND p.role = 'end_customer'
        SQL
      end
    end
    validate_check_constraint :trips, name: "trips_payer_split_by"
    validate_check_constraint :trip_parties, name: "trip_parties_share_value"
    validate_foreign_key :trip_parties, :calendars
    validate_foreign_key :trip_stops, :trip_parties
    validate_foreign_key :trip_stop_students, :trip_parties
    add_index :trip_parties, :calendar_id, where: "calendar_id IS NOT NULL", algorithm: :concurrently
    add_index :trip_stops, :trip_party_id, where: "trip_party_id IS NOT NULL", algorithm: :concurrently
    add_index :trip_stop_students, :trip_party_id, where: "trip_party_id IS NOT NULL", algorithm: :concurrently
  end

  def down
    remove_index :trip_stop_students, :trip_party_id, algorithm: :concurrently
    remove_index :trip_stops, :trip_party_id, algorithm: :concurrently
    remove_index :trip_parties, :calendar_id, algorithm: :concurrently
    remove_column :client_invoice_line_runs, :split_share
    remove_column :trip_stop_students, :trip_party_id
    remove_column :trip_stops, :trip_party_id
    remove_column :trip_parties, :charge_no_school_days
    remove_column :trip_parties, :calendar_id
    remove_column :trip_parties, :share_value
    remove_check_constraint :trips, name: "trips_payer_split_by"
    remove_column :trips, :payer_split_by
  end
end
