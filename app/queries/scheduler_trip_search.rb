# The Scheduler's trip search (V7-I1; prototype schHay / schHitOf / schFind). A run matches when every word of q is in its text
# (Trip ID, name, client, End Customer, school, stops and return points, flight, kind, plate, make, model, driver, operator), or
# when q without spaces and dashes is (so "tid 100-123" finds TID100123). The days shown (from..to) come first, then the next
# AHEAD_DAYS and the last BACK_DAYS with one row per repeating trip (its nearest day).
# One SQL query: the runs of the window (company + date, so only those partitions are read), with each trip's (as its revision on the run, V9-R2) and route's text built once.
class SchedulerTripSearch
  MIN_CHARS = 2
  MAX_CHARS = 100
  MAX_WORDS = 8
  MAX_DAYS = 42
  AHEAD_DAYS = 45
  BACK_DAYS = 14
  DAY_ROWS = 8
  OTHER_ROWS = 6
  INCLUDES = [ :vehicle, :driver, :operator_driver, :operator, :client, :trip, { school_route: { plan: :school } } ].freeze
  RUN_COLUMNS = %i[id date trip_id trip_revision_id school_route_id vehicle_id original_vehicle_id driver_id operator_driver_id operator_id
                   client_id kind trip_label driver_name start_time].freeze

  Hit = Struct.new(:id, :date, :start_time, :trip_id, :school_route_id, :vehicle_id, :original_vehicle_id, :trip_label) do
    def series = [ trip_id, school_route_id, start_time, vehicle_id ]
  end

  Result = Data.define(:day, :other, :day_total, :other_total, :occurrence_ids, :unassigned_ids, :vehicle_ids)

  attr_reader :q, :from, :to

  # scope: the runs the user may see; vehicles: the fleet the grid shows.
  def initialize(scope, vehicles, q:, from:, to: from)
    @scope = scope
    @vehicles = vehicles
    @q = q.to_s.strip.first(MAX_CHARS).downcase
    @from = from
    @to = to
    raise ApplicationService::Error, "Pick up to #{MAX_DAYS} days" if to < from || (to - from).to_i >= MAX_DAYS
  end

  def call
    return Result.new([], [], 0, 0, [], [], []) if compact.length < MIN_CHARS

    shown, others = hits.partition { it.date.between?(from, to) }
    shown.sort_by! { [ it.date, it.start_time, it.trip_label, it.id ] }
    others = nearest_of_each_series(others)

    Result.new(
      day: records(shown.first(DAY_ROWS)), other: records(others.first(OTHER_ROWS)), day_total: shown.size, other_total: others.size,
      occurrence_ids: shown.map(&:id), unassigned_ids: shown.reject(&:vehicle_id).map(&:id), vehicle_ids: vehicle_ids(shown)
    )
  end

  private

  def compact = @compact ||= q.gsub(/[\s-]+/, "")

  # Buses serving the trips found on the days shown (a replaced run's first bus too, for its ghost) and buses that match q themselves.
  def vehicle_ids(shown)
    (shown.flat_map { [ it.vehicle_id, it.original_vehicle_id ] }.compact | @vehicles.search(q).pluck(:id)).sort
  end

  # Next days first, then past days; a repeating trip once.
  def nearest_of_each_series(others)
    ahead, back = others.partition { it.date > to }
    ahead.sort_by! { [ it.date, it.start_time, it.trip_label, it.id ] }
    back.sort_by! { [ -it.date.jd, it.start_time, it.trip_label, it.id ] }
    (ahead + back).uniq(&:series)
  end

  def records(list)
    return [] if list.empty?

    found = @scope.where(id: list.map(&:id), date: list.map(&:date).uniq).includes(*INCLUDES).index_by(&:id)
    list.filter_map { found[it.id] }
  end

  def hits
    TripOccurrence.connection.select_rows(sql, "Scheduler trip search").map do |row|
      hit = Hit.new(*row)
      hit.date = Date.parse(hit.date) if hit.date.is_a?(String)
      hit
    end
  end

  def sql
    runs = @scope.visible.between(from - BACK_DAYS, to + AHEAD_DAYS).select(*RUN_COLUMNS).to_sql
    "WITH runs AS MATERIALIZED (#{runs}), #{TripOccurrence.sanitize_sql_array([ MATCH_SQL, binds ])}"
  end

  def binds
    words = q.split.first(MAX_WORDS)
    { whole: like(compact), words: words.map { like(it) } }
  end

  def like(text) = "%#{TripOccurrence.sanitize_sql_like(text)}%"

  KIND_SQL = "CASE runs.kind #{Trip::KIND_NAMES.map { |k, name| "WHEN '#{k}' THEN '#{name}'" }.join(' ')} WHEN 'school_route' THEN 'School Route' END".freeze

  # `hay` is the text with "|" between the fields; `full` adds the same text without spaces and dashes.
  MATCH_SQL = <<~SQL.freeze
    trip_text AS (
      SELECT r.id, concat_ws('|', t.title, t.label, t.route_label, t.service_for, r.flight_number, r.flight_city, c.name,
        (SELECT string_agg(pc.name, '|') FROM trip_parties tp JOIN clients pc ON pc.id = tp.client_id
          WHERE tp.trip_id = t.id AND tp.client_id IS DISTINCT FROM t.client_id),
        (SELECT string_agg(concat_ws('|', s.name, s.return_name, s.address), '|') FROM trip_stops s WHERE s.trip_revision_id = r.id)) AS text
      FROM trip_revisions r
      JOIN trips t ON t.id = r.trip_id
      LEFT JOIN clients c ON c.id = t.client_id
      WHERE r.id IN (SELECT trip_revision_id FROM runs)
    ),
    route_text AS (
      SELECT r.id, concat_ws('|', concat_ws(' ', sc.short_name, r.label), sc.name, p.session,
        (SELECT string_agg(s.name, '|') FROM school_route_stops s WHERE s.school_route_id = r.id)) AS text
      FROM school_routes r
      JOIN school_plans p ON p.id = r.school_plan_id
      JOIN schools sc ON sc.id = p.school_id
      WHERE r.id IN (SELECT school_route_id FROM runs)
    ),
    hays AS (
      SELECT runs.id, runs.date, runs.start_time, runs.trip_id, runs.school_route_id, runs.vehicle_id, runs.original_vehicle_id,
        runs.trip_label,
        lower(concat_ws('|', runs.trip_label, #{KIND_SQL}, tt.text, rt.text, c.name, v.plate, concat_ws(' ', v.make, v.model),
          v.driver_name, d.name, od.name, runs.driver_name, o.name)) AS hay
      FROM runs
      LEFT JOIN trip_text tt ON tt.id = runs.trip_revision_id
      LEFT JOIN route_text rt ON rt.id = runs.school_route_id
      LEFT JOIN clients c ON c.id = runs.client_id
      LEFT JOIN vehicles v ON v.id = runs.vehicle_id
      LEFT JOIN drivers d ON d.id = runs.driver_id
      LEFT JOIN operator_drivers od ON od.id = runs.operator_driver_id
      LEFT JOIN operators o ON o.id = runs.operator_id
    )
    SELECT id, date, start_time, trip_id, school_route_id, vehicle_id, original_vehicle_id, trip_label
    FROM (SELECT hays.*, hay || '|' || regexp_replace(hay, '[\\s-]+', '', 'g') AS full_text FROM hays) matched
    WHERE full_text LIKE :whole OR full_text LIKE ALL (ARRAY[:words])
  SQL
end
