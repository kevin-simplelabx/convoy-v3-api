# V4-B1: own buses can be rented. vehicles.ownership_type = owned | rental (`ownership` is already the own / managed /
# external reading of operator_id); the rental terms and the agreement file live in vehicle_rentals.
class AddRentalsToVehicles < ActiveRecord::Migration[8.1]
  def change
    add_column :vehicles, :ownership_type, :string, null: false, default: "owned"
    add_check_constraint :vehicles, "ownership_type IN ('owned', 'rental')", name: "vehicles_ownership_type", validate: false
    add_check_constraint :vehicles, "ownership_type = 'owned' OR operator_id IS NULL", name: "vehicles_rental_own_bus_only", validate: false

    create_table :vehicle_rentals do |t|
      t.references :company, null: false, foreign_key: true, index: false
      t.references :vehicle, null: false, foreign_key: true, index: { unique: true }
      t.string :rental_company, null: false
      t.decimal :monthly_price, precision: 12, scale: 2, null: false
      t.date :starts_on, null: false
      t.date :ends_on
      t.string :agreement
      t.references :document_read, foreign_key: true
      t.timestamps
    end
    add_index :vehicle_rentals, :company_id
    add_check_constraint :vehicle_rentals, "ends_on IS NULL OR ends_on >= starts_on", name: "vehicle_rentals_dates"
  end
end
