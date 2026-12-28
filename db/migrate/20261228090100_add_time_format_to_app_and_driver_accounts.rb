# V9-A1: the person's own Time Format, for the texts the server writes to them: Convoy App account, Driver app account (Q2).
class AddTimeFormatToAppAndDriverAccounts < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    %i[app_accounts driver_accounts].each do |table|
      add_column table, :time_format, :string, null: false, default: "12", if_not_exists: true
      add_check_constraint table, "time_format IN ('12', '24')", name: "#{table}_time_format", validate: false, if_not_exists: true
      validate_check_constraint table, name: "#{table}_time_format"
    end
  end

  def down
    %i[app_accounts driver_accounts].each { remove_column it, :time_format }
  end
end
