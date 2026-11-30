class ValidateParentOkOnChildNotifications < ActiveRecord::Migration[8.1]
  def change
    validate_check_constraint :child_notifications, name: "child_notifications_kind"
  end
end
