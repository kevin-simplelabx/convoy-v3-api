# V8-R3 / C1: the shared place fields (PlaceFields) on every place table: the place picked from the search (Reset Pin)
# and address_by_hand; booking standby areas also get the address they lacked. trip_stops.notes_split: one note for the
# driver and riders, or two. Data step: a stop whose two notes are the same (or both empty) is one note; any other
# (an old trip with only a driver note) stays split, so a driver's note never reaches riders. Safe to run twice.
class AddPlaceFields < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  TABLES = %i[trip_stops trip_standbys booking_trip_points booking_trip_standbys].freeze

  def up
    TABLES.each do |table|
      next unless table_exists?(table) # trip_standbys became trip_legs (V8-R1); a rerun skips it

      add_column table, :place_name, :string, if_not_exists: true
      add_column table, :place_lat, :decimal, precision: 10, scale: 7, if_not_exists: true
      add_column table, :place_lng, :decimal, precision: 10, scale: 7, if_not_exists: true
      add_column table, :place_address, :text, if_not_exists: true
      add_column table, :address_by_hand, :boolean, default: false, null: false, if_not_exists: true
    end
    add_column :booking_trip_standbys, :address, :text, if_not_exists: true
    add_column :trip_stops, :notes_split, :boolean, default: false, null: false, if_not_exists: true

    say_with_time "trip_stops.notes_split = true where the driver and rider notes differ" do
      safety_assured do
        execute <<~SQL.squish
          UPDATE trip_stops SET notes_split = true
          WHERE notes_split = false AND COALESCE(btrim(driver_note), '') <> COALESCE(btrim(rider_note), '')
        SQL
      end
    end
  end

  def down
    remove_column :trip_stops, :notes_split
    remove_column :booking_trip_standbys, :address
    TABLES.each do |table|
      remove_column table, :address_by_hand
      remove_column table, :place_address
      remove_column table, :place_lng
      remove_column table, :place_lat
      remove_column table, :place_name
    end
  end
end
