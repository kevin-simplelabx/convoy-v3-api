# V7-R6 (redesign): the road pins of a route sit on the point they follow. `path_after` = the pins between this point and
# the next one in travel order, as a 2-D numeric array [[lat, lng], ...] ('{}' = the road the router picks). It replaces
# trip_route_vias (pins keyed by direction + from_position), and booking points get the same column (V7-F1 fills it).
# Pins of a direction-2 run over the way-there stops walked back are dropped: the prototype only draws a way-back path
# when the way back has its own stops (none exist in any database: nothing is released).
class MoveRouteViasOntoPoints < ActiveRecord::Migration[8.1]
  SHAPE = "cardinality(path_after) = 0 OR (array_ndims(path_after) = 2 AND array_length(path_after, 2) = 2)"

  TABLES = %i[trip_stops booking_trip_points].freeze

  disable_ddl_transaction!

  def up
    transaction do
      TABLES.each do |table|
        add_column table, :path_after, :decimal, precision: 10, scale: 7, array: true, null: false, default: []
        add_check_constraint table, SHAPE, name: "#{table}_path_after_shape", validate: false
      end
      # Data move inside the same transaction as the new columns (the tables are small; nothing is released).
      safety_assured do
        execute <<~SQL.squish
          UPDATE trip_stops s SET path_after = v.path
          FROM (SELECT trip_id, direction, from_position, array_agg(ARRAY[lat, lng] ORDER BY position) AS path
                FROM trip_route_vias GROUP BY trip_id, direction, from_position) v
          WHERE s.trip_id = v.trip_id AND s.direction = v.direction AND s.position = v.from_position
        SQL
      end
      drop_table :trip_route_vias
    end
    TABLES.each { validate_check_constraint it, name: "#{it}_path_after_shape" }
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
