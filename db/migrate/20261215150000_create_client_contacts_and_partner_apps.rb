# V4-B3: people of a client (and of a main contractor's customer) for the trip form pickers, and the Convoy Admin list of
# partner apps main contractors ask our drivers to use.
class CreateClientContactsAndPartnerApps < ActiveRecord::Migration[8.1]
  def change
    create_table :client_contacts do |t|
      t.references :company, null: false, foreign_key: true, index: false
      t.references :client, null: false, foreign_key: true, index: false
      t.references :client_end_customer, foreign_key: true, index: false
      t.string :name, null: false
      t.string :role
      t.string :phone
      t.string :email
      t.datetime :discarded_at
      t.timestamps
    end
    add_index :client_contacts, %i[client_id client_end_customer_id discarded_at], name: "index_client_contacts_on_client_and_customer"
    add_index :client_contacts, :company_id
    add_index :client_contacts, :client_end_customer_id, where: "client_end_customer_id IS NOT NULL"

    create_table :partner_apps do |t|
      t.string :name, null: false
      t.string :android_package
      t.string :ios_app_id
      t.string :ios_url_scheme
      t.boolean :active, null: false, default: true
      t.timestamps
    end
    add_index :partner_apps, "lower(name)", unique: true, name: "index_partner_apps_on_lower_name"
  end
end
