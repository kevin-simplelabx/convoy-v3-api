# V5-A1 (Q1, Q1b): the driver's shift log as periods. One row per On … Off (ended_at null while on, at most one open per
# account); started_at null = an Off with no On before it in the log (the app starts On and does not log that). Who
# switched it (manual | trip_start | disposal_start | reminder), the company picked on the phone, the run when a trip
# switched it on, and the phone's event ids so a retried send changes nothing. `driver_shift_events` is converted once,
# then dropped with `driver_accounts.on_shift` / `shift_changed_at` (nothing is released yet).
class ConvertDriverShiftEventsToPeriods < ActiveRecord::Migration[8.1]
  SOURCES = "('manual', 'trip_start', 'disposal_start', 'reminder')".freeze

  def up
    create_table :driver_shifts do |t|
      t.references :driver_account, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.timestamptz :started_at
      t.timestamptz :ended_at
      t.string :start_source
      t.string :end_source
      t.references :start_company, foreign_key: { to_table: :companies, on_delete: :nullify }
      t.bigint :start_occurrence_id
      t.date :start_occurrence_date
      t.string :start_event_id
      t.string :end_event_id
      t.timestamps
    end
    add_index :driver_shifts, %i[driver_account_id started_at]
    add_index :driver_shifts, :driver_account_id, unique: true, where: "ended_at IS NULL", name: "index_driver_shifts_one_open"
    add_index :driver_shifts, %i[driver_account_id start_event_id], unique: true, where: "start_event_id IS NOT NULL"
    add_index :driver_shifts, %i[driver_account_id end_event_id], unique: true, where: "end_event_id IS NOT NULL"
    add_check_constraint :driver_shifts, "started_at IS NOT NULL OR ended_at IS NOT NULL", name: "driver_shifts_has_a_time"
    add_check_constraint :driver_shifts, "ended_at IS NULL OR started_at IS NULL OR ended_at >= started_at", name: "driver_shifts_order"
    add_check_constraint :driver_shifts, "start_source IS NULL OR start_source IN #{SOURCES}", name: "driver_shifts_start_source"
    add_check_constraint :driver_shifts, "end_source IS NULL OR end_source IN #{SOURCES}", name: "driver_shifts_end_source"

    # Events → periods, per account in time order: an On opens a period (none open), an Off closes it; the first Off
    # with nothing before it keeps the driver off (started_at null). Repeats were never stored.
    safety_assured do
      rows = select_rows("SELECT driver_account_id, on_shift, at, source FROM driver_shift_events ORDER BY driver_account_id, at, id")
      rows.group_by(&:first).each_value { |events| convert(events) }
      drop_table :driver_shift_events
      remove_column :driver_accounts, :on_shift
      remove_column :driver_accounts, :shift_changed_at
    end
  end

  def down
    add_column :driver_accounts, :on_shift, :boolean, null: false, default: true
    add_column :driver_accounts, :shift_changed_at, :timestamptz
    create_table :driver_shift_events do |t|
      t.references :driver_account, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.boolean :on_shift, null: false
      t.timestamptz :at, null: false
      t.string :source, null: false
      t.timestamps
    end
    add_index :driver_shift_events, %i[driver_account_id at]
    execute <<~SQL.squish
      INSERT INTO driver_shift_events (driver_account_id, on_shift, at, source, created_at, updated_at)
      SELECT driver_account_id, TRUE, started_at, start_source, now(), now() FROM driver_shifts WHERE started_at IS NOT NULL
      UNION ALL
      SELECT driver_account_id, FALSE, ended_at, end_source, now(), now() FROM driver_shifts WHERE ended_at IS NOT NULL
    SQL
    execute <<~SQL.squish
      UPDATE driver_accounts a SET on_shift = NOT EXISTS (SELECT 1 FROM driver_shifts s WHERE s.driver_account_id = a.id AND s.ended_at IS NOT NULL
                                                          AND NOT EXISTS (SELECT 1 FROM driver_shifts o WHERE o.driver_account_id = a.id AND o.ended_at IS NULL)),
                                   shift_changed_at = (SELECT max(greatest(started_at, ended_at)) FROM driver_shifts s WHERE s.driver_account_id = a.id)
    SQL
    drop_table :driver_shifts
  end

  private

  def convert(events)
    open = nil
    any = false
    events.each do |account_id, on, at, source|
      if on && open.nil?
        open = { driver_account_id: account_id, started_at: at, start_source: source }
      elsif !on && open
        insert(open.merge(ended_at: at, end_source: source))
        open = nil
        any = true
      elsif !on && !any
        insert(driver_account_id: account_id, ended_at: at, end_source: source)
        any = true
      end
    end
    insert(open) if open
  end

  def insert(row)
    cols = row.keys + %i[created_at updated_at]
    values = row.values.map { connection.quote(it) } + %w[now() now()]
    execute("INSERT INTO driver_shifts (#{cols.join(', ')}) VALUES (#{values.join(', ')})")
  end
end
