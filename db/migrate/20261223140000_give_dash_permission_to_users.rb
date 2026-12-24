# V7-C1: the Company Dashboard now needs the dash permission; every existing member keeps it (one-off).
class GiveDashPermissionToUsers < ActiveRecord::Migration[8.1]
  def up
    safety_assured do # not released; one UPDATE on a small table
      execute <<~SQL.squish
        UPDATE users SET permissions = array_prepend('dash', permissions)
        WHERE company_id IS NOT NULL AND NOT ('dash' = ANY(permissions))
      SQL
    end
  end

  def down
    safety_assured { execute "UPDATE users SET permissions = array_remove(permissions, 'dash')" }
  end
end
