class ValidateAppAccountsJoinedVia < ActiveRecord::Migration[8.1]
  def change
    validate_check_constraint :app_accounts, name: "app_accounts_joined_via"
  end
end
