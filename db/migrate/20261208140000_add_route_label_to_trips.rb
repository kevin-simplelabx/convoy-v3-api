# Corporate Shuttle Route Label + Colour (V3 G1): the sign riders know the bus by (route_label, <= 32) and its swatch (route_color, hex).
class AddRouteLabelToTrips < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_column :trips, :route_label, :string, limit: 32
    add_column :trips, :route_color, :string, limit: 7
    add_check_constraint :trips, "route_color IS NULL OR route_color ~ '^#[0-9A-F]{6}$'", name: "trips_route_color_hex", validate: false
  end
end
