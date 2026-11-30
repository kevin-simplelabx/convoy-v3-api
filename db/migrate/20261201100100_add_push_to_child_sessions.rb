# Convoy App child mode (WIP D3a): the child phone's push token (goes with the session) and the Account switches
# Bus Is Coming (notify_near) and Bus Changes (notify_changes), both on by default. They only turn pop-ups on or off.
class AddPushToChildSessions < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_column :child_sessions, :push_token, :string
    add_column :child_sessions, :notify_near, :boolean, null: false, default: true
    add_column :child_sessions, :notify_changes, :boolean, null: false, default: true
    add_index :child_sessions, :push_token, unique: true, where: "push_token IS NOT NULL", algorithm: :concurrently
  end
end
