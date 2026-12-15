# V4-C1: road distances and drive times answered by OSRM, kept 30 days (Roads). Shared by every company: a road is a road.
# Points are rounded to 5 decimals (about 1 m) so the same two pins always hit the same row.
class CreateRoadLegs < ActiveRecord::Migration[8.1]
  def change
    create_table :road_legs do |t|
      t.decimal :from_lat, precision: 8, scale: 5, null: false
      t.decimal :from_lng, precision: 8, scale: 5, null: false
      t.decimal :to_lat, precision: 8, scale: 5, null: false
      t.decimal :to_lng, precision: 8, scale: 5, null: false
      t.decimal :km, precision: 9, scale: 3, null: false
      t.integer :seconds, null: false
      t.timestamptz :fetched_at, null: false
    end
    add_index :road_legs, %i[from_lat from_lng to_lat to_lng], unique: true, name: "index_road_legs_on_pair"
    add_index :road_legs, :fetched_at
  end
end
