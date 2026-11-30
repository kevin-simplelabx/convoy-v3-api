# Staff Access (C2–C4): the work email domains whose staff see a Managed Client's shuttles in the Convoy App. A platform
# table (Convoy Admin approves rows of every company): sent → confirmed (the client's contact, from the emailed link) →
# live (Convoy Admin) or declined. Replaces clients.email_domains (no real users: nothing to move, the seed makes the
# Live rows).
class CreateClientEmailDomains < ActiveRecord::Migration[8.1]
  def change
    create_table :client_email_domains do |t|
      t.references :company, null: false, foreign_key: true, index: false
      t.references :client, null: false, foreign_key: true
      t.string :domain, null: false
      t.string :contact_name, null: false
      t.string :contact_email, null: false
      t.string :status, null: false, default: "sent"
      t.datetime :sent_at, null: false
      t.references :sent_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.datetime :confirmed_at
      t.datetime :decided_at
      t.references :decided_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.string :decided_by_name
      t.string :reason
      t.string :token_digest
      t.timestamps

      t.check_constraint "status IN ('sent', 'confirmed', 'live', 'declined')", name: "client_email_domains_status"
      # One open row per transport company and domain (any client); declined rows stay as history.
      t.index %i[company_id domain], unique: true, where: "status <> 'declined'", name: "index_client_email_domains_open"
      t.index :domain, where: "status = 'live'", name: "index_client_email_domains_live"
      t.index :token_digest, unique: true, where: "token_digest IS NOT NULL"
      t.index %i[status sent_at]
    end

    # Links of a domain that stopped being Live end (hidden at once; invited again if the domain is Live again).
    remove_check_constraint :client_riders, name: "client_riders_status"
    add_check_constraint :client_riders, "status IN ('invited', 'accepted', 'declined', 'removed', 'ended')", name: "client_riders_status", validate: false

    # No real users yet: the column goes in the same release (the Staff Access card replaces it).
    safety_assured { remove_column :clients, :email_domains, :string, array: true, default: [], null: false }
  end
end
