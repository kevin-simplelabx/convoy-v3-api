# V5-A3 (R1): the regions a company or driver can be in become a table (`Country`, was config/presets/countries.yml).
# Convoy Admin switches `open` (Regions page); the Driver app reads open / coming soon. The five presets are inserted here
# (reference data, nothing is released yet) and kept in step by `Country.sync_presets!` (seed `00_0_regions`).
class CreateRegions < ActiveRecord::Migration[8.1]
  def up
    create_table :regions, id: false do |t|
      t.string :code, null: false, primary_key: true
      t.string :name, null: false
      t.boolean :open, null: false, default: false
      t.string :timezone, null: false
      t.string :currency, null: false
      t.string :phone_prefix, null: false
      t.string :map, null: false
      t.text :weather
      t.text :traffic
      t.integer :position, null: false, default: 0
      t.references :changed_by, foreign_key: { to_table: :users }
      t.datetime :changed_at
      t.timestamps
    end

    YAML.load_file(Rails.root.join("config/presets/countries.yml")).each_with_index do |h, i|
      safety_assured do # inserts into the table created above (empty, not yet used by anything)
        execute sanitize_sql([ <<~SQL.squish, h["code"], h["name"], h["live"], h["timezone"], h["currency"], h["phone_prefix"], h["map"], h["weather"], h["traffic"], i ])
        INSERT INTO regions (code, name, open, timezone, currency, phone_prefix, map, weather, traffic, position, created_at, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, now(), now())
      SQL
      end
    end
  end

  def down
    drop_table :regions
  end

  private

  def sanitize_sql(args) = ActiveRecord::Base.sanitize_sql_array(args)
end
