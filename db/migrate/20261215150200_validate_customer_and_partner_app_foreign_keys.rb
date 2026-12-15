class ValidateCustomerAndPartnerAppForeignKeys < ActiveRecord::Migration[8.1]
  def change
    validate_foreign_key :client_sites, :client_end_customers
    validate_foreign_key :trips, :partner_apps
  end
end
