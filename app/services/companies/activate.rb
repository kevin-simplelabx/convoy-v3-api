# A company starts "Using Convoy" (Convoy Admin > Sign-ups) when its first run ends: activated_at is set once and never
# moves. Called wherever a run ends (driver End / Force End, office Force End, the clock completing runs); one cheap
# update by primary key, a no-op once set.
module Companies
  module Activate
    module_function

    def call(company_ids, at: Time.current)
      ids = Array(company_ids).compact.uniq
      return if ids.empty?

      Company.where(id: ids, activated_at: nil).update_all(activated_at: at, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    end

    # Every company with a completed run and no activated_at yet takes the end of its first one (the migration did the
    # same; seeds call this after making their runs).
    def backfill!
      Company.connection.exec_update(<<~SQL.squish)
        UPDATE companies SET activated_at = first.at
        FROM (SELECT company_id, MIN(COALESCE(ended_at, ends_at)) AS at FROM trip_occurrences
              WHERE status = 'completed' GROUP BY company_id) first
        WHERE companies.id = first.company_id AND companies.activated_at IS NULL
      SQL
    end
  end
end
