# V5-D1 (Q10, Q10b): Live Ops (Today > Right Now > Live Ops). A view watches one corporate or school client today; the page
# shows the views the user can see (own private ones + every shared one) as tabs. Edit / delete: anyone who can see the view.
# live_view_prefs keeps each user's tab order and last open tab (the prototype kept them in the browser). Filters are not
# saved (they reset on reload). Deleting a view removes only the view.
class CreateLiveViews < ActiveRecord::Migration[8.1]
  def change
    create_table :live_views do |t|
      t.references :company, null: false, foreign_key: true
      t.references :client, null: false, foreign_key: { on_delete: :cascade }
      t.string :name, null: false
      t.string :share, null: false, default: "me"
      t.references :created_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.integer :lock_version, null: false, default: 0
      t.timestamps
    end
    add_check_constraint :live_views, "share IN ('me', 'all')", name: "live_views_share"
    add_check_constraint :live_views, "btrim(name) <> '' AND char_length(name) <= 60", name: "live_views_name"

    create_table :live_view_prefs do |t|
      t.references :company, null: false, foreign_key: true, index: false
      t.references :user, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.bigint :view_ids, array: true, null: false, default: []
      t.references :last_view, foreign_key: { to_table: :live_views, on_delete: :nullify }
      t.timestamps
    end
    add_index :live_view_prefs, %i[user_id company_id], unique: true
    add_index :live_view_prefs, :company_id
  end
end
