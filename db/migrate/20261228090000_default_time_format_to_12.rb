# V9-A1 (Q1): times show as 5:35 PM by default. The companies on "24" never chose it (it was the default), so they move
# to "12" once, with an audit each. Safe to run twice: a company moved before keeps what it picked since.
class DefaultTimeFormatTo12 < ActiveRecord::Migration[8.1]
  COMMENT = "V9-A1: Time Format is 12-hour by default".freeze

  def up
    change_column_default :companies, :time_format, from: "24", to: "12"
    safety_assured { execute(<<~SQL.squish) } # a few rows, one statement
      WITH moved AS (
        UPDATE companies SET time_format = '12', updated_at = now()
        WHERE time_format = '24' AND NOT EXISTS (
          SELECT 1 FROM audits a WHERE a.auditable_type = 'Company' AND a.auditable_id = companies.id AND a.comment = '#{COMMENT}')
        RETURNING id)
      INSERT INTO audits (auditable_type, auditable_id, action, audited_changes, version, comment, created_at)
      SELECT 'Company', moved.id, 'update', '{"time_format": ["24", "12"]}'::jsonb,
             COALESCE((SELECT MAX(version) FROM audits a WHERE a.auditable_type = 'Company' AND a.auditable_id = moved.id), 0) + 1, '#{COMMENT}', now()
      FROM moved
    SQL
  end

  # The companies stay on 12-hour (they can pick 24-hour in Company Settings).
  def down = change_column_default(:companies, :time_format, from: "12", to: "24")
end
