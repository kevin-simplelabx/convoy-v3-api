# The Dry Runs page (V4-D3): every dry run of the company, newest first. Tabs (the status of a dry run, one each):
#   done      the driver sent it to the office (done_at)
#   cancelled its run was cancelled and nothing came back (only under All)
#   overdue   the deadline (else the end of the run) has passed, nothing back
#   due_soon  that time is within DUE_SOON_DAYS
#   upcoming  later
# `q` looks at the trip, the original trip, its Trip ID, the bus plate and the driver. Counts ignore `q`.
class DryRunsQuery
  TABS = %w[all upcoming due_soon done overdue].freeze
  DUE_SOON_DAYS = 3
  STATUSES = { "upcoming" => "Upcoming", "due_soon" => "Due Soon", "done" => "Done", "overdue" => "Overdue", "cancelled" => "Cancelled" }.freeze

  DRIVER_SQL = "COALESCE(done_drivers.name, drivers.name, operator_drivers.name, trip_occurrences.driver_name)"
  JOINS = <<~SQL.squish.freeze
    INNER JOIN trips ON trips.id = trip_dry_runs.trip_id AND trips.discarded_at IS NULL
    INNER JOIN trip_occurrences ON trip_occurrences.trip_id = trips.id AND trip_occurrences.status <> 'removed'
    LEFT JOIN trips source_trips ON source_trips.id = trip_dry_runs.source_trip_id
    LEFT JOIN vehicles ON vehicles.id = trip_occurrences.vehicle_id
    LEFT JOIN drivers ON drivers.id = trip_occurrences.driver_id
    LEFT JOIN drivers done_drivers ON done_drivers.id = trip_dry_runs.driver_id
    LEFT JOIN operator_drivers ON operator_drivers.id = trip_occurrences.operator_driver_id
  SQL
  SELECT = <<~SQL.squish.freeze
    trip_dry_runs.*, trip_occurrences.id AS occurrence_id, trip_occurrences.date AS occurrence_date,
    trip_occurrences.start_time AS occurrence_start_time, trip_occurrences.end_time AS occurrence_end_time,
    trip_occurrences.starts_at AS occurrence_starts_at, vehicles.id AS vehicle_ref_id, vehicles.plate AS vehicle_plate,
    #{DRIVER_SQL} AS driver_label,
    (SELECT COUNT(*) FROM dry_run_photos p WHERE p.trip_dry_run_id = trip_dry_runs.id) AS photos_taken,
    (SELECT COUNT(*) FROM trip_stops s WHERE s.trip_id = trip_dry_runs.trip_id AND s.photo_asked) AS photos_asked,
    (SELECT COUNT(*) FROM trip_stops s WHERE s.trip_id = trip_dry_runs.trip_id AND s.use <> 'via') AS stops_count
  SQL

  def initialize(scope: TripDryRun.all, tab: "all", q: nil, now: Time.current)
    @scope = scope
    @tab = TABS.include?(tab.to_s) ? tab.to_s : "all"
    @q = q.to_s.strip
    @now = now
  end

  # The rows of the tab, newest first, with the extra columns the page needs.
  def rows
    scope = base
    scope = scope.where("#{status_sql} = ?", @tab) unless @tab == "all"
    scope = search(scope) if @q.present?
    scope.select(SELECT, "#{status_sql} AS status_key").order("trip_occurrences.starts_at DESC, trip_dry_runs.id DESC")
         .preload(:source_trip, trip: Trip.shape(:stops))
  end

  def find(id) = base.select(SELECT, "#{status_sql} AS status_key").preload(:source_trip, trip: Trip.shape(:stops)).find(id)

  # { all, upcoming, due_soon, done, overdue } — `all` includes cancelled.
  def counts
    by = base.group(Arel.sql(status_sql)).count
    TABS.drop(1).to_h { [ it, by.fetch(it, 0) ] }.merge("all" => by.values.sum)
  end

  private

  def base = @scope.joins(JOINS)

  # The moment a dry run is judged by: its deadline, else when its run ends.
  def due_sql = "COALESCE(trip_dry_runs.due_at, trip_occurrences.ends_at)"

  def status_sql
    now = TripDryRun.connection.quote(@now.utc.iso8601(6))
    soon = TripDryRun.connection.quote((@now + DUE_SOON_DAYS.days).utc.iso8601(6))
    <<~SQL.squish
      CASE WHEN trip_dry_runs.done_at IS NOT NULL THEN 'done'
           WHEN trip_occurrences.status = 'cancelled' THEN 'cancelled'
           WHEN #{due_sql} < #{now}::timestamptz THEN 'overdue'
           WHEN #{due_sql} < #{soon}::timestamptz THEN 'due_soon'
           ELSE 'upcoming' END
    SQL
  end

  def search(scope)
    like = "%#{TripDryRun.sanitize_sql_like(@q.downcase)}%"
    scope.where(<<~SQL.squish, like:)
      lower(trips.title) LIKE :like OR lower(source_trips.title) LIKE :like OR lower(vehicles.plate) LIKE :like
      OR lower(#{DRIVER_SQL}) LIKE :like OR lower('TID' || trips.trip_no) LIKE :like OR lower('TID' || source_trips.trip_no) LIKE :like
    SQL
  end
end
