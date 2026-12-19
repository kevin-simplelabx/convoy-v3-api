# V5-A3: companies.country and driver_accounts.country point to regions (validated in the next migration).
class AddRegionForeignKeys < ActiveRecord::Migration[8.1]
  def change
    add_foreign_key :companies, :regions, column: :country, primary_key: :code, validate: false
    add_foreign_key :driver_accounts, :regions, column: :country, primary_key: :code, validate: false
  end
end
