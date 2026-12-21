# V6-A3 Vehicle type on each bus: a type can be a seat range (min_seats..seats), a VIP layout, and have a body bigger
# than its seats (Premium Coach 23 on a 45-seat body: size and picture follow the body). Each bus can have a picked
# type; none picked = the type suggested from its seats (VehicleTypes::ForVehicle).
class VehicleTypeOnEachBus < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_column :vehicle_types, :min_seats, :integer
    add_column :vehicle_types, :vip, :boolean, default: false, null: false
    add_column :vehicle_types, :body_seats, :integer
    add_check_constraint :vehicle_types, "min_seats IS NULL OR (min_seats > 0 AND min_seats < seats)", name: "vehicle_types_min_seats", validate: false
    add_check_constraint :vehicle_types, "body_seats IS NULL OR body_seats > 0", name: "vehicle_types_body_seats", validate: false

    add_column :vehicles, :vehicle_type_id, :bigint
    add_index :vehicles, :vehicle_type_id, where: "vehicle_type_id IS NOT NULL", algorithm: :concurrently
    add_foreign_key :vehicles, :vehicle_types, validate: false
  end
end
