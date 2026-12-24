# V7-R2 (redesign): an End Customer (whom a transport-company client serves) is a `clients` row with `main_contractor_id`
# and `managed = false` (true once Add as Client makes it a Managed Client). It replaces client_end_customers.
# `client_end_customer_id` on trips, bookings, client_contacts and client_sites keeps its name and now points to clients;
# every `client_id` owner stays the main contractor (decisions.md 2026-12-24).
# Names: Managed Clients are unique by name in the company; a main contractor's End Customers are unique by name on its
# list (both ignore case). End Customer rows get normal CL codes from the company's client_code sequence.
class MoveEndCustomersIntoClients < ActiveRecord::Migration[8.1]
  TABLES = %i[trips bookings client_contacts client_sites].freeze

  disable_ddl_transaction!

  def up
    # The old name rule (company + name) would refuse an End Customer named like a Managed Client.
    remove_index :clients, name: "index_clients_on_company_id_and_name_not_individual", algorithm: :concurrently

    transaction do
      add_column :clients, :managed, :boolean, null: false, default: true
      add_column :clients, :main_contractor_id, :bigint
      add_column :clients, :legacy_end_customer_id, :bigint
      add_foreign_key :clients, :clients, column: :main_contractor_id, validate: false
      add_check_constraint :clients, "managed OR main_contractor_id IS NOT NULL", name: "clients_unmanaged_needs_main_contractor", validate: false
      add_check_constraint :clients, "main_contractor_id IS NULL OR main_contractor_id <> id", name: "clients_main_contractor_not_self", validate: false

      # Data move in the same transaction (small tables; nothing is released).
      safety_assured do
        execute <<~SQL.squish
          INSERT INTO clients (company_id, name, kind, code, managed, main_contractor_id, legacy_end_customer_id, created_at, updated_at)
          SELECT ec.company_id, ec.name, 'company',
                 'CL' || CASE WHEN n.num < 100000 THEN lpad(n.num::text, 5, '0') ELSE n.num::text END,
                 false, ec.client_id, ec.id, ec.created_at, ec.updated_at
          FROM client_end_customers ec
          JOIN (SELECT e.id, COALESCE(s.value, 0) + row_number() OVER (PARTITION BY e.company_id ORDER BY e.id) AS num
                FROM client_end_customers e
                LEFT JOIN company_sequences s ON s.company_id = e.company_id AND s.name = 'client_code') n ON n.id = ec.id
        SQL
        execute <<~SQL.squish
          INSERT INTO company_sequences (company_id, name, value, created_at, updated_at)
          SELECT e.company_id, 'client_code', COUNT(*), now(), now() FROM client_end_customers e GROUP BY e.company_id
          ON CONFLICT (company_id, name) DO UPDATE SET value = company_sequences.value + EXCLUDED.value, updated_at = now()
        SQL
        TABLES.each do |table|
          remove_foreign_key table, :client_end_customers
          execute <<~SQL.squish
            UPDATE #{table} t SET client_end_customer_id = c.id FROM clients c WHERE c.legacy_end_customer_id = t.client_end_customer_id
          SQL
          add_foreign_key table, :clients, column: :client_end_customer_id, validate: false
        end
        remove_column :clients, :legacy_end_customer_id
      end
      drop_table :client_end_customers
    end

    validate_foreign_key :clients, column: :main_contractor_id
    validate_check_constraint :clients, name: "clients_unmanaged_needs_main_contractor"
    validate_check_constraint :clients, name: "clients_main_contractor_not_self"
    TABLES.each { validate_foreign_key it, column: :client_end_customer_id }

    add_index :clients, :main_contractor_id, where: "main_contractor_id IS NOT NULL", algorithm: :concurrently
    add_index :clients, "company_id, lower((name)::text)", unique: true, algorithm: :concurrently,
              name: "index_clients_managed_name", where: "managed AND discarded_at IS NULL AND kind <> 'individual'"
    add_index :clients, "main_contractor_id, lower((name)::text)", unique: true, algorithm: :concurrently,
              name: "index_clients_end_customer_name", where: "main_contractor_id IS NOT NULL AND discarded_at IS NULL"
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
