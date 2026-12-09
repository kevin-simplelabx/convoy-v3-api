# The name the driver goes by (V3 I4, gap 4.7): optional, the app greets them with it and Convoy OS shows it beside the full name.
class AddPreferredNameToDriverAccounts < ActiveRecord::Migration[8.1]
  def change
    add_column :driver_accounts, :preferred_name, :string
  end
end
