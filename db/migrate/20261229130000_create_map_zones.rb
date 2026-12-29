# V9-F1: map zones for the whole of Singapore (regions, planning areas, subzones) in one platform table, replacing
# ura_subzones (332 subzones only, east / north-east data). Stop codes already assigned never change: subzone codes
# are the same URA codes as before. rings = full detail (point-in-subzone lookup); outline = light, for the map.
class CreateMapZones < ActiveRecord::Migration[8.1]
  def change
    create_table :map_zones do |t|
      t.string :level, null: false
      t.string :code, null: false
      t.string :name, null: false
      t.string :planning_area_code
      t.string :region_code
      t.float :centre_lat, null: false
      t.float :centre_lng, null: false
      t.decimal :km2, precision: 8, scale: 3, null: false
      t.jsonb :rings, null: false
      t.jsonb :outline, null: false
      t.float :min_lat, null: false
      t.float :max_lat, null: false
      t.float :min_lng, null: false
      t.float :max_lng, null: false
      t.timestamps
      t.check_constraint "level IN ('region', 'planning_area', 'subzone')", name: "map_zones_level_check"
    end
    add_index :map_zones, :code, unique: true
    add_index :map_zones, :level
    add_index :map_zones, %i[level min_lat max_lat]
  end
end
