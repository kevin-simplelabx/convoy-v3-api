# V7-C2: Dashboard by role. A company's own start for a role (saved from View As > Customise by someone with the Users
# permission); without a row the role starts from config/presets/dashboard_roles.yml. A user's own layout may now be
# "period only" (pages NULL = the cards follow the role; period NULL = the role's period).
class CreateDashboardRoleLayouts < ActiveRecord::Migration[8.1]
  def change
    create_table :dashboard_role_layouts do |t|
      t.references :company, null: false, foreign_key: true, index: false
      t.string :role, null: false
      t.string :period, null: false
      t.jsonb :pages, null: false # layout snapshot, same shape as dashboard_layouts.pages
      t.references :updated_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.timestamps

      t.index %i[company_id role], unique: true
    end

    # dashboard_layouts is small and not released yet: dropping NOT NULL / a default needs no table rewrite.
    change_column_null :dashboard_layouts, :pages, true
    change_column_default :dashboard_layouts, :pages, from: [], to: nil
    change_column_null :dashboard_layouts, :period, true
    change_column_default :dashboard_layouts, :period, from: "d7", to: nil
  end
end
