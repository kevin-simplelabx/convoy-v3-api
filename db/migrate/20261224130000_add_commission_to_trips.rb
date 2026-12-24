# V7-G1: Bill To + Commission. Bill To is which trip_parties row is billed (V7-R1), so no column for it. The commission
# we pay the transport-company client when its End Customer is billed lives on the trip: kind amount | percent and the
# value (an amount is per trip / day / month like the price; a percent is of the price before GST, at most 100).
# The commission is paid through Operator Payments to the Managed Operator linked to that client (clients.operator_id, Q8).
class AddCommissionToTrips < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    transaction do
      add_column :trips, :commission_kind, :string
      add_column :trips, :commission_value, :decimal, precision: 12, scale: 2
      add_check_constraint :trips, "commission_kind IS NULL OR commission_kind IN ('amount', 'percent')", name: "trips_commission_kind", validate: false
      add_check_constraint :trips, "(commission_kind IS NULL) = (commission_value IS NULL) AND (commission_value IS NULL OR commission_value > 0) " \
                                   "AND (commission_kind IS DISTINCT FROM 'percent' OR commission_value <= 100)",
                           name: "trips_commission_value", validate: false
      add_column :clients, :operator_id, :bigint
      add_foreign_key :clients, :operators, validate: false
    end
    validate_check_constraint :trips, name: "trips_commission_kind"
    validate_check_constraint :trips, name: "trips_commission_value"
    validate_foreign_key :clients, :operators
    add_index :clients, :operator_id, where: "operator_id IS NOT NULL", algorithm: :concurrently
  end

  def down
    remove_index :clients, :operator_id, algorithm: :concurrently
    remove_column :clients, :operator_id
    remove_check_constraint :trips, name: "trips_commission_value"
    remove_check_constraint :trips, name: "trips_commission_kind"
    remove_column :trips, :commission_value
    remove_column :trips, :commission_kind
  end
end
