# V8-E1 / E2 (Convoy AI): `prefer` + `context` of a trip_fill read; `progress` = what the streamed answer has shown so far
# (a snapshot for the poll, not data to query); `started_at` (the job began the Claude call) and `cancelled_at` (Stop).
# Status gains `cancelled` (string column, no constraint). The partial index serves the sweeper of stuck pending reads.
class AddProgressAndOptionsToDocumentReads < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_column :document_reads, :prefer, :string, if_not_exists: true
    add_column :document_reads, :context, :string, if_not_exists: true
    add_column :document_reads, :progress, :jsonb, if_not_exists: true
    add_column :document_reads, :started_at, :datetime, if_not_exists: true
    add_column :document_reads, :cancelled_at, :datetime, if_not_exists: true
    add_index :document_reads, :created_at, where: "status = 'pending'", name: "index_document_reads_pending",
                                             algorithm: :concurrently, if_not_exists: true
  end
end
