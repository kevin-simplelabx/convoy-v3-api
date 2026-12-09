class CreateAppReleases < ActiveRecord::Migration[8.1]
  def change
    create_table :app_releases do |t|
      t.string :app, null: false
      t.string :version, null: false
      # Parsed from version, so releases sort numerically (1.0.10 after 1.0.9) in SQL
      t.integer :major, :minor, :patch, null: false
      t.integer :build
      t.date :release_date, null: false
      t.string :status, null: false, default: "draft"
      t.references :created_by, foreign_key: { to_table: :users }
      t.references :updated_by, foreign_key: { to_table: :users }
      t.timestamps
    end
    add_index :app_releases, %i[app version], unique: true
    add_check_constraint :app_releases, "app IN ('driver', 'consumer')", name: "app_releases_app"
    add_check_constraint :app_releases, "status IN ('draft', 'live')", name: "app_releases_status"

    create_table :app_release_items do |t|
      t.references :app_release, null: false, foreign_key: true
      t.integer :position, null: false
      t.string :icon, null: false
      t.string :title_en, null: false
      t.string :title_zh_hans
      t.string :title_zh_hant
      t.string :line_en, null: false
      t.string :line_zh_hans
      t.string :line_zh_hant
      t.timestamps
    end
    add_index :app_release_items, %i[app_release_id position], unique: true
    add_check_constraint :app_release_items, "position BETWEEN 1 AND 5", name: "app_release_items_position"
  end
end
