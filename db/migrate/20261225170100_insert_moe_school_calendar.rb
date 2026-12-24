# V8-C4 data step: the built-in MOE School Calendar row and its days (terms + holidays) from
# config/presets/moe_school_holidays.yml, the same rule as `Calendar.sync_moe!` (seed 00_1_moe_calendar): a year is
# copied only when the row has no day in it, so Convoy Admin's later edits stay. Safe to run twice. Companies' own
# calendars (copies of MOE made before) are not touched.
class InsertMoeSchoolCalendar < ActiveRecord::Migration[8.1]
  def up
    preset = YAML.load_file(Rails.root.join("config/presets/moe_school_holidays.yml"))
    safety_assured do # inserts reference rows (one calendar + its days); no existing row changes
      execute sanitize_sql([ <<~SQL.squish, preset["name"] ])
        INSERT INTO calendars (company_id, built_in, key, name, kind, created_at, updated_at)
        VALUES (NULL, true, 'moe', ?, 'school', now(), now())
        ON CONFLICT (key) WHERE key IS NOT NULL DO NOTHING
      SQL
      id = select_value("SELECT id FROM calendars WHERE key = 'moe'")
      known = select_values("SELECT DISTINCT EXTRACT(YEAR FROM starts_on)::int FROM calendar_days WHERE calendar_id = #{id.to_i}")
      rows = preset["terms"].map { [ "term", it ] } + preset["holidays"].map { [ "hol", it ] }
      rows.reject { known.include?(it[1]["from"][0, 4].to_i) }.each do |kind, d|
        execute sanitize_sql([ <<~SQL.squish, id, kind, d["from"], d["to"].presence || d["from"], d["label"] ])
          INSERT INTO calendar_days (company_id, calendar_id, kind, starts_on, ends_on, label, created_at, updated_at)
          VALUES (NULL, ?, ?, ?, ?, ?, now(), now())
        SQL
      end
    end
  end

  def down
    # The row is removed by 20261225170000's down.
  end

  private

  def sanitize_sql(args) = ActiveRecord::Base.sanitize_sql_array(args)
end
