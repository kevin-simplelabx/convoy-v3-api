class ValidateTripsRouteColorHex < ActiveRecord::Migration[8.1]
  def change
    validate_check_constraint :trips, name: "trips_route_color_hex"
  end
end
