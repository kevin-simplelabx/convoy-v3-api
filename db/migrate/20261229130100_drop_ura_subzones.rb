# V9-F1: map_zones (seeded by db/seeds/05_map_zones.rb) replaces ura_subzones. No table points to ura_subzones by
# foreign key (Stop#subzone_code / StopPoint#subzone_code are plain strings), so dropping it is safe.
class DropUraSubzones < ActiveRecord::Migration[8.1]
  def change
    drop_table :ura_subzones, if_exists: true do |t|
      t.string :code, null: false
      t.string :name, null: false
      t.string :planning_area, null: false
      t.string :planning_area_code, null: false
      t.string :region, null: false
      t.jsonb :rings, null: false
      t.float :min_lat, null: false
      t.float :max_lat, null: false
      t.float :min_lng, null: false
      t.float :max_lng, null: false
    end
  end
end
