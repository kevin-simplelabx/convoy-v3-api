# V8-R7: copies every file of the 13 old file tables into `attachments` (Attachments::LegacyMove: rows by SQL, files from
# <old_model>/<mount>/<id>/ to attachment/file/<id>/ on the same storage), checks every old row has its attachment and its
# file, then drops the 9 file-only tables and the file columns of the 4 tables that keep their own data (insurance
# documents, log cards, handover photos, dry run photos). Old files stay on the storage (rake attachments:purge_legacy).
# No DDL transaction: the copy is safe to run again after a failure (legacy_key), and a failed check stops before the drop.
class MoveFilesIntoAttachments < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  OLD_TABLES = %w[booking_attachments trip_attachments driver_time_off_files occurrence_time_change_files school_payout_files
                  occurrence_report_photos school_bus_bay_photos trip_stop_photos trip_standby_photos].freeze
  OLD_COLUMNS = { vehicle_insurance_documents: %i[file], vehicle_log_cards: %i[file], vehicle_handover_photos: %i[photo marked_photo],
                  dry_run_photos: %i[photo] }.freeze

  def up
    result = Attachments::LegacyMove.call
    say "attachments: #{result[:copied]} copied, #{result[:skipped]} already there, #{result[:missing_files].size} files missing at the old path"
    result[:missing_files].each { say "  missing: #{it}", true }
    problems = Attachments::LegacyMove.problems
    raise "Attachments not moved, nothing dropped:\n#{problems.join("\n")}" if problems.any?

    # The rows and files are copied and checked above; the old tables and columns are no longer read.
    safety_assured do
      transaction do
        OLD_TABLES.each { drop_table it, if_exists: true }
        OLD_COLUMNS.each { |table, columns| columns.each { remove_column table, it, if_exists: true } }
        remove_index :attachments, :legacy_key, if_exists: true
        remove_column :attachments, :legacy_key
      end
    end
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
