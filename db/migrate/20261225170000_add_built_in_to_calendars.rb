# V8-C4: the built-in MOE School Calendar is one `calendars` row with no company (company_id NULL, built_in true,
# key 'moe'), shared by every company. Its days (calendar_days.company_id NULL) are the MOE holidays and the four
# terms (kind 'term', built-in only). CHECK: built-in <=> no company. The row and its days are made by the next
# migration (data step) and kept by the seed `00_1_moe_calendar`.
class AddBuiltInToCalendars < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    add_column :calendars, :built_in, :boolean, default: false, null: false, if_not_exists: true
    add_column :calendars, :key, :string, if_not_exists: true
    change_column_null :calendars, :company_id, true
    change_column_null :calendar_days, :company_id, true
    unless check_constraint_exists?(:calendars, name: "calendars_built_in_no_company")
      add_check_constraint :calendars, "built_in = (company_id IS NULL)", name: "calendars_built_in_no_company", validate: false
    end
    validate_check_constraint :calendars, name: "calendars_built_in_no_company"
    add_index :calendars, :key, unique: true, where: "key IS NOT NULL", algorithm: :concurrently, if_not_exists: true
  end

  def down
    remove_index :calendars, :key, algorithm: :concurrently, if_exists: true
    remove_check_constraint :calendars, name: "calendars_built_in_no_company", if_exists: true
    safety_assured do
      execute "DELETE FROM calendar_days WHERE company_id IS NULL"
      execute "DELETE FROM calendars WHERE company_id IS NULL"
    end
    change_column_null :calendar_days, :company_id, false
    change_column_null :calendars, :company_id, false
    remove_column :calendars, :key, if_exists: true
    remove_column :calendars, :built_in, if_exists: true
  end
end
