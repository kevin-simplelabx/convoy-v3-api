# V4-B3: a site can belong to a main contractor's customer; a trip names the partner app its driver must use.
class AddCustomerAndPartnerAppReferences < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_reference :client_sites, :client_end_customer, foreign_key: { validate: false }, index: { algorithm: :concurrently }
    add_reference :trips, :partner_app, foreign_key: { validate: false }, index: { algorithm: :concurrently }
  end
end
