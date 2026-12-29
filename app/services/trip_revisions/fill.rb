# V9-R2 data step (migration 20261228160100, `rake trip_revisions:fill`): one revision per trip that has none, from the old
# columns on `trips`; a line (same id) for every timing and stop; the shape rows and the stored runs point at them.
# Plain SQL over every company. Safe to run twice: only rows without a revision / line are written. Returns row counts.
module TripRevisions
  class Fill < ApplicationService
    COLUMNS = TripRevision::COLUMNS
    SHAPE_TABLES = %w[trip_stops trip_runs trip_legs trip_run_groups trip_vehicle_slots trip_vehicle_requirements trip_price_cells].freeze

    def call
      ApplicationRecord.transaction do
        out = { "revisions" => revisions }
        %w[stop run].each { |kind| out["#{kind} lines"] = lines(kind) }
        SHAPE_TABLES.each { |table| out["#{table} → revision"] = point(table) }
        out["trip_occurrences → revision"] = point("trip_occurrences")
        out
      end
    end

    private

    def revisions
      list = COLUMNS.join(", ")
      exec(<<~SQL.squish)
        INSERT INTO trip_revisions (company_id, trip_id, created_by_id, valid_from, one_day, #{list}, created_at, updated_at)
        SELECT t.company_id, t.id, t.created_by_id, t.starts_on, FALSE, #{COLUMNS.map { "t.#{it}" }.join(', ')}, t.created_at, t.updated_at
        FROM trips t WHERE NOT EXISTS (SELECT 1 FROM trip_revisions r WHERE r.trip_id = t.id) ORDER BY t.id
      SQL
    end

    def lines(kind)
      exec(<<~SQL.squish)
        INSERT INTO trip_#{kind}_lines (id, company_id, trip_id, created_at, updated_at)
        SELECT x.id, x.company_id, x.trip_id, x.created_at, now() FROM trip_#{kind}s x WHERE x.line_id IS NULL
        ON CONFLICT (id) DO NOTHING
      SQL
      exec("UPDATE trip_#{kind}s SET line_id = id WHERE line_id IS NULL")
    end

    # Only a trip's first revision can be meant: rows without one are from before revisions.
    def point(table)
      exec(<<~SQL.squish)
        UPDATE #{table} x SET trip_revision_id = r.id
        FROM (SELECT DISTINCT ON (trip_id) trip_id, id FROM trip_revisions WHERE NOT one_day ORDER BY trip_id, valid_from) r
        WHERE x.trip_id = r.trip_id AND x.trip_revision_id IS NULL
      SQL
    end

    def exec(sql) = ApplicationRecord.connection.exec_update(sql)
  end
end
