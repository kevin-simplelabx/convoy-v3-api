# V7-E1: each company's Public Booking Form settings (convoy.sg/<slug>/booking) and the vehicle types it offers.
class CreatePublicBookingForms < ActiveRecord::Migration[8.1]
  def change
    create_table :public_booking_forms do |t|
      t.references :company, null: false, foreign_key: true, index: { unique: true }
      t.boolean :enabled, null: false, default: false
      t.string :slug, null: false, limit: 30
      t.string :old_slugs, null: false, array: true, default: [] # earlier short names, redirected to slug
      t.references :rate_card, foreign_key: { on_delete: :nullify } # null = the company's default card
      t.boolean :show_estimate, null: false, default: true
      t.references :set_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.datetime :set_at
      t.timestamps

      t.index :slug, unique: true
      t.index :old_slugs, using: :gin
    end

    create_table :public_booking_form_vehicle_types do |t|
      t.references :company, null: false, foreign_key: true
      t.references :public_booking_form, null: false, foreign_key: { on_delete: :cascade }, index: false
      # cascade: a removed vehicle type simply stops being offered
      t.references :vehicle_type, null: false, foreign_key: { on_delete: :cascade }
      t.timestamps

      t.index %i[public_booking_form_id vehicle_type_id], unique: true, name: "index_public_booking_form_types_unique"
    end
  end
end
