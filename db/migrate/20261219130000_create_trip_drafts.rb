# V5-F3: New Trip form drafts kept on the server, per user (the prototype keeps them per browser: convoy.tripDrafts.v1).
# The id is made by the client, so the form can save before any round trip. `form` is the unsaved form snapshot (a snapshot,
# so jsonb); the summary columns are what the "You have a trip you did not finish" strip shows without loading the form.
class CreateTripDrafts < ActiveRecord::Migration[8.1]
  def change
    create_table :trip_drafts, id: :uuid do |t|
      t.references :company, null: false, foreign_key: true, index: false
      t.references :user, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.jsonb :form, null: false, default: {}
      t.string :title
      t.string :client_name
      t.string :kind
      t.integer :stops_count, null: false, default: 0
      t.string :first_stops, array: true, null: false, default: []
      t.date :trip_date
      t.timestamptz :first_saved_at, null: false
      t.timestamps
    end
    add_index :trip_drafts, %i[user_id company_id updated_at], name: "index_trip_drafts_on_owner_and_updated_at"
    add_index :trip_drafts, :company_id
  end
end
