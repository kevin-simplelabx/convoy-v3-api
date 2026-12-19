# V5-G1: Convoy App splash taglines (the bank was a JS file in the prototype). The app downloads the active rows and picks on
# the phone (shuffle bag per audience). `reference` (the pop-culture source) is internal and never sent.
class CreateAppTaglines < ActiveRecord::Migration[8.1]
  def change
    create_table :app_taglines do |t|
      t.string :code, null: false, limit: 12
      t.string :audience, null: false, limit: 16
      t.string :tagline, null: false, limit: 120
      t.string :reference, limit: 120
      t.integer :min_age, limit: 2
      t.integer :max_age, limit: 2
      t.boolean :signature, null: false, default: false
      t.boolean :active, null: false, default: true
      t.integer :position, null: false
      t.timestamps
    end
    add_index :app_taglines, :code, unique: true
    add_index :app_taglines, %i[active position]
    add_check_constraint :app_taglines, "audience IN ('kids', 'general', 'parent', 'school_staff', 'corporate')", name: "app_taglines_audience_check"
    add_check_constraint :app_taglines, "min_age IS NULL OR max_age IS NULL OR min_age <= max_age", name: "app_taglines_age_range_check"
  end
end
