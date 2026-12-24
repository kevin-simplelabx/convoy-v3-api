# V8-R2: one log of a run's status changes (from, to, event, who, source, when). It replaces the "who / when" columns of
# trip_occurrences that no query filters on (cancelled_by_id, ended_by_id, missed_at; dropped in the next migration).
# Points at the run by (occurrence_id, occurrence_date): trip_occurrences is partitioned, so no FK (as the other run tables).
# Data: every run's current status is written into the log once (safe to run twice: runs that have a row are left out).
# from_status is null on these rows (the status before is not known).
class CreateOccurrenceStatusChanges < ActiveRecord::Migration[8.1]
  def up
    create_table :occurrence_status_changes do |t|
      t.references :company, null: false, foreign_key: true, index: false
      t.bigint :occurrence_id, null: false
      t.date :occurrence_date, null: false
      t.string :from_status
      t.string :to_status, null: false
      t.string :event, null: false
      t.references :by_user, foreign_key: { to_table: :users, on_delete: :nullify }, index: { where: "by_user_id IS NOT NULL" }
      t.references :by_driver_account, foreign_key: { to_table: :driver_accounts, on_delete: :nullify }, index: { where: "by_driver_account_id IS NOT NULL" }
      t.boolean :by_client, null: false, default: false
      t.string :by_name
      t.string :source, null: false
      t.timestamptz :at, null: false
      t.text :note
      t.timestamptz :created_at, null: false
    end
    add_index :occurrence_status_changes, %i[occurrence_id occurrence_date at], name: "index_occurrence_status_changes_on_run"
    add_index :occurrence_status_changes, %i[company_id at]

    safety_assured do
      # New table; the runs are only read. Office marks and Force End from the drawer have ended_by_id; a Force End from the
      # Driver app has none (driver_end forced). The job's rows are dated when they became due (missed: start + 120 min).
      execute <<~SQL.squish
        INSERT INTO occurrence_status_changes (company_id, occurrence_id, occurrence_date, from_status, to_status, event, by_user_id,
                                               by_client, by_name, source, at, note, created_at)
        SELECT o.company_id, o.id, o.date, NULL, o.status,
               CASE WHEN o.status = 'cancelled' AND o.driver_end = 'skipped' THEN 'driver_skip'
                    WHEN o.status = 'cancelled' THEN 'cancel'
                    WHEN o.status = 'missed' THEN 'miss'
                    WHEN o.completed_via = 'office' THEN 'office_done'
                    WHEN o.completed_via = 'force_end' AND o.ended_by_id IS NULL THEN 'driver_force_end'
                    WHEN o.completed_via = 'force_end' THEN 'force_end'
                    ELSE 'complete' END,
               CASE WHEN o.status = 'cancelled' THEN o.cancelled_by_id WHEN o.status = 'completed' THEN o.ended_by_id END,
               o.status = 'cancelled' AND o.cancelled_by_client,
               u.name,
               CASE WHEN o.status = 'cancelled' AND o.driver_end = 'skipped' THEN 'driver'
                    WHEN o.status = 'cancelled' THEN 'os'
                    WHEN o.status = 'missed' THEN 'job'
                    WHEN o.completed_via = 'office' THEN 'os'
                    WHEN o.completed_via = 'force_end' AND o.ended_by_id IS NULL THEN 'driver'
                    WHEN o.completed_via = 'force_end' THEN 'os'
                    ELSE 'job' END,
               CASE WHEN o.status = 'cancelled' THEN COALESCE(o.cancelled_at, o.updated_at)
                    WHEN o.status = 'missed' THEN COALESCE(o.missed_at, o.starts_at + interval '120 minutes')
                    WHEN o.completed_via IN ('office', 'force_end') THEN COALESCE(o.ended_at, o.updated_at)
                    ELSE o.ends_at END,
               CASE WHEN o.status = 'completed' AND o.completed_via IN ('driver', 'auto') THEN o.completed_via END,
               now()
        FROM trip_occurrences o
        LEFT JOIN users u ON u.id = CASE WHEN o.status = 'cancelled' THEN o.cancelled_by_id WHEN o.status = 'completed' THEN o.ended_by_id END
        WHERE o.status IN ('cancelled', 'missed', 'completed')
          AND NOT EXISTS (SELECT 1 FROM occurrence_status_changes c WHERE c.occurrence_id = o.id AND c.occurrence_date = o.date)
      SQL
    end
  end

  def down
    drop_table :occurrence_status_changes
  end
end
