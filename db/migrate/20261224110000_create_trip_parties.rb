# V7-R1 (redesign): one table for a trip's parties (client | end_customer | school) and who is billed, so Bill To (G1)
# and several schools (G2) need no extra columns or tables. trips.client_id stays the main client (kept in step by the
# model); the trip's End Customer moves into its party row, so trips.client_end_customer_id goes.
# Client Invoices key a billed run by run + client: client_invoice_line_runs gets client_id (from its invoice).
# Nothing is released and the tables are small, so the data steps run inside the migration.
class CreateTripParties < ActiveRecord::Migration[8.1]
  def up
    create_table :trip_parties do |t|
      t.references :company, null: false, foreign_key: true
      t.references :trip, null: false, foreign_key: true, index: false
      t.references :client, null: false, foreign_key: true
      t.string :role, null: false
      t.integer :position, null: false, default: 0
      t.boolean :billed, null: false, default: false
      t.timestamps
      t.check_constraint "role IN ('client', 'end_customer', 'school')", name: "trip_parties_role"
    end
    add_index :trip_parties, %i[trip_id client_id], unique: true
    add_index :trip_parties, :trip_id, unique: true, where: "role = 'client'", name: "index_trip_parties_one_client"
    add_index :trip_parties, :trip_id, unique: true, where: "role = 'end_customer'", name: "index_trip_parties_one_end_customer"
    add_index :trip_parties, :client_id, where: "billed", name: "index_trip_parties_billed_client"

    safety_assured do
      # One billed main row per trip with a client; plus the End Customer row (not billed) where one is set.
      execute <<~SQL.squish
        INSERT INTO trip_parties (company_id, trip_id, client_id, role, position, billed, created_at, updated_at)
        SELECT company_id, id, client_id, CASE WHEN kind = 'school_run' AND NOT subcontracted THEN 'school' ELSE 'client' END,
               0, true, now(), now()
        FROM trips WHERE client_id IS NOT NULL
      SQL
      execute <<~SQL.squish
        INSERT INTO trip_parties (company_id, trip_id, client_id, role, position, billed, created_at, updated_at)
        SELECT company_id, id, client_end_customer_id, 'end_customer', 1, false, now(), now()
        FROM trips WHERE client_end_customer_id IS NOT NULL AND client_end_customer_id IS DISTINCT FROM client_id
      SQL
      # Readers moved to the party row (Trip#client_end_customer_id); bookings, contacts and sites keep their column.
      remove_column :trips, :client_end_customer_id

      add_column :client_invoice_line_runs, :client_id, :bigint
      execute <<~SQL.squish
        UPDATE client_invoice_line_runs r SET client_id = i.client_id
        FROM client_invoice_lines l JOIN client_invoices i ON i.id = l.client_invoice_id
        WHERE l.id = r.client_invoice_line_id
      SQL
      change_column_null :client_invoice_line_runs, :client_id, false
      add_foreign_key :client_invoice_line_runs, :clients
      # A run is billed once per party (Q11); with one billed party Billable also refuses a run billed to anyone.
      remove_index :client_invoice_line_runs, name: "index_client_invoice_line_runs_billed_once"
      add_index :client_invoice_line_runs, %i[occurrence_id occurrence_date client_id], unique: true, where: "active",
                                                                                         name: "index_client_invoice_line_runs_billed_once"
      add_index :client_invoice_line_runs, :client_id
    end
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
