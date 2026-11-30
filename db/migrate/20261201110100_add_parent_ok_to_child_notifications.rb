# Child notification kind parent_ok (WIP D3b): a Bus Not Required entry answered the child's Ask My Parent.
class AddParentOkToChildNotifications < ActiveRecord::Migration[8.1]
  def up
    remove_check_constraint :child_notifications, name: "child_notifications_kind"
    add_check_constraint :child_notifications, "kind IN ('near', 'at_stop', 'late', 'change_today', 'coming_up', 'notice', 'parent_ok')",
                         name: "child_notifications_kind", validate: false
  end

  def down
    remove_check_constraint :child_notifications, name: "child_notifications_kind"
    add_check_constraint :child_notifications, "kind IN ('near', 'at_stop', 'late', 'change_today', 'coming_up', 'notice')",
                         name: "child_notifications_kind", validate: false
  end
end
