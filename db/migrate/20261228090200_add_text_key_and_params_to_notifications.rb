# V9-R6: the bell / inbox lines keep data, not finished text: `text_key` = which sentence (NotificationTexts), `params` = its
# snapshot (times in minutes, dates, plate, names). title / body stay for words a person wrote and for the rows made before.
class AddTextKeyAndParamsToNotifications < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  TABLES = %i[driver_notifications app_notifications child_notifications].freeze

  def up
    TABLES.each do |table|
      add_column table, :text_key, :string, if_not_exists: true
      add_column table, :params, :jsonb, null: false, default: {}, if_not_exists: true
      change_column_null table, :title, true
      change_column_null table, :body, true
      add_check_constraint table, "text_key IS NOT NULL OR title IS NOT NULL", name: "#{table}_text", validate: false, if_not_exists: true
      validate_check_constraint table, name: "#{table}_text"
    end
  end

  # Only while no row has been written with a text_key (their title is empty).
  def down
    TABLES.each do |table|
      remove_check_constraint table, name: "#{table}_text"
      safety_assured { change_column_null table, :title, false }
      safety_assured { change_column_null table, :body, false } unless table == :driver_notifications
      remove_column table, :text_key
      remove_column table, :params
    end
  end
end
