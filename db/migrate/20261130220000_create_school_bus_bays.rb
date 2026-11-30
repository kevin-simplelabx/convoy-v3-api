# C5: a school's own School Bus Bay (one per school, no pin): name, Street View link, where to wait, up to 3 photos.
# Not a library stop; the Convoy App child's My Stops shows it as the "At school" stop.
class CreateSchoolBusBays < ActiveRecord::Migration[8.1]
  def change
    create_table :school_bus_bays do |t|
      t.references :company, null: false, foreign_key: true, index: false
      t.references :school, null: false, foreign_key: { on_delete: :cascade }, index: { unique: true }
      t.string :name
      t.string :street_view_url
      t.text :where_to_wait
      t.references :updated_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.timestamps
    end

    create_table :school_bus_bay_photos do |t|
      t.references :company, null: false, foreign_key: true, index: false
      t.references :school_bus_bay, null: false, foreign_key: { on_delete: :cascade }
      t.string :photo, null: false
      t.integer :position, null: false, default: 0
      t.timestamps
    end
  end
end
