# Makes a trip's stored occurrences match what the generator says, between two dates (rules in .notes/domains/occurrences.md):
# - a missing row is inserted (past dates too, so a backdated trip has its history);
# - a row that has started (starts_at <= now, or its driver pressed Start before that) is never changed;
# - a future row is updated when its inputs changed, keeping the fields a person changed (overridden_fields);
# - a future row the trip no longer makes is deleted, or marked removed when something hangs on it (issue, edits);
# - a date the calendar skips is a row with status skipped (and why), for Trip History.
# Runs under an advisory lock per trip. Returns the ids of the rows inserted, changed or removed; their watchers and drivers
# (before and after) hear about them on the WebSocket (Realtime).
module Occurrences
  class Sync < ApplicationService
    HORIZON_DAYS = 120
    BACKFILL_DAYS = 400
    # parties: a School Run with 2+ schools runs by their calendars (V7-G2).
    TRIP_INCLUDES = [ :parties, { assignments: :slots }, Trip.shape(:vehicle_slots, :price_cells, { runs: :slots }) ].freeze

    def self.horizon = Date.current + HORIZON_DAYS

    # Takes the per-trip / per-route advisory locks up front, in one order (a write over many trips, such as a Plan apply, would
    # otherwise take them one by one as it goes and could deadlock with another). Inside a transaction; Sync taking one again
    # in the same transaction is fine (advisory locks stack per session).
    def self.lock!(trips: [], routes: [])
      keys = trips.map { lock_key(Trip, it) } + routes.map { lock_key(SchoolRoute, it) }
      keys.uniq.sort.each { TripOccurrence.connection.execute("SELECT pg_advisory_xact_lock(#{it})") }
    end

    def self.lock_key(klass, record) = Zlib.crc32("trip_occurrences:#{klass.name}:#{record.respond_to?(:id) ? record.id : record}")

    ROUTE_INCLUDES = [ :vehicle_changes, :replacements, { plan: :school } ].freeze

    # routes: School Bus routes (SchoolRoute records or ids) to sync as well. Dates past the horizon are never stored.
    # bell: the caller's DriverApp::RunNotifications, which it flushes itself (Trips::SaveFrom: once the route change is written).
    def initialize(trips: [], routes: [], from: nil, to: nil, now: Time.current, bell: nil)
      @given_bell = bell
      @trips = trips
      @routes = routes
      @from = from
      @to = to
      @now = now
    end

    def call
      trips = Trip.with_discarded.includes(*TRIP_INCLUDES).where(id: ids(@trips)).to_a
      routes = SchoolRoute.includes(*ROUTE_INCLUDES).where(id: ids(@routes)).to_a
      return [] if trips.empty? && routes.empty?

      to = [ @to || self.class.horizon, self.class.horizon ].min
      starts = trips.map(&:starts_on) + routes.map { |r| r.plan.effective_from }
      # A trip moved to a later first date still has its runs on the dates before it.
      starts << TripOccurrence.where(trip_id: trips.map(&:id)).where("starts_at > ?", @now).minimum(:date) if @from.nil? && trips.any?
      from = @from || [ starts.compact.min, Date.current - BACKFILL_DAYS ].max
      return [] if from > to

      Partitions.ensure!(from, to)
      company = (trips.first || routes.first).company
      @fleet = Fleet.new
      ctx = Calendars::Context.for(company, from:, to:)
      index = ReplacementIndex.new(from, to)
      @generator = Generator.new(context: ctx, fleet: @fleet, replacements: index)
      @route_generator = RouteGenerator.new(context: ctx, fleet: @fleet, replacements: index)
      @bell = @given_bell || DriverApp::RunNotifications.new(now: @now)
      @touched = []
      TripOccurrence.transaction do
        ids = trips.flat_map { |trip| sync_trip(trip, from, to) } + routes.flat_map { |route| sync_route(route, from, to) }
        @bell.flush unless @given_bell
        Realtime.runs_changed(@touched)
        ids
      end
    end

    private

    def ids(list) = Array(list).map { |x| x.respond_to?(:id) ? x.id : x }

    def sync_trip(trip, from, to)
      write(trip, TripOccurrence.where(trip_id: trip.id), from, to) do |existing|
        trip.kept? ? @generator.rows(trip, [ from, trip.starts_on ].max, to, existing:) : []
      end
    end

    def sync_route(route, from, to)
      write(route, TripOccurrence.where(school_route_id: route.id), from, to) do |existing|
        driven_before(route, @route_generator.rows(route, from, to, existing:), existing)
      end
    end

    # A plan split on a day some of its runs had started: they stay with the version they were driven on (Plans::CarryRoute), so
    # this version does not make them again.
    def driven_before(route, rows, existing)
      late = rows.select { it.date <= @now.to_date && !existing.key?(it.identity) }
      return rows if late.empty? || !SchoolPlanChange.exists?(school_plan_id: route.school_plan_id)

      plan = route.plan
      others = SchoolRoute.joins(:plan).where(number: route.number, school_plans: { school_id: plan.school_id, session: plan.session }).where.not(id: route.id)
      driven = TripOccurrence.where(school_route_id: others.select(:id), date: late.map(&:date)).where.not(status: %w[removed skipped]).pluck(:date).to_set
      rows - late.select { driven.include?(it.date) }
    end

    # Compare the stored rows of one trip or route with what its generator says (the block) and write the difference.
    def write(source, scope, from, to)
      TripOccurrence.connection.execute("SELECT pg_advisory_xact_lock(#{lock_key(source)})")
      existing = scope.where(date: from..to).index_by(&:identity)
      desired = yield(existing)
      inserts = []
      changed = []

      desired.each do |row|
        occ = existing.delete(row.identity)
        if occ.nil? then inserts << row
        elsif future?(occ) && (occ.source_digest != row.digest || occ.removed?) then changed << update(occ, row)
        end
      end
      gone = existing.values.select { |occ| future?(occ) && !occ.removed? }
      kept = with_records(gone)
      gone.each { |occ| changed << remove(occ, kept.include?(occ.id)) }
      changed.compact + insert(source.company_id, inserts)
    end

    DRIVER_SEES = %i[driver_id operator_driver_id vehicle_id starts_at].freeze

    # Not started: its start is still to come and its driver has not pressed Start early.
    def future?(occ) = occ.starts_at > @now && occ.started_at.nil?

    def insert(company_id, rows)
      return [] if rows.empty?

      now = Time.current
      records = rows.map do |r|
        r.to_h.merge(company_id:, status: r.skip_reason ? "skipped" : "scheduled", source_digest: r.digest, created_at: now, updated_at: now)
         .merge(Stamps.for(nil, r.to_h, now:)).reverse_merge(vehicle_assigned_at: nil, vehicle_assigned_by_id: nil, driver_assigned_at: nil)
      end
      ids = insert_rows(records)
      @bell.inserted(company_id, ids.zip(rows))
      ids.zip(records) { |id, r| @touched << { id:, date: r[:date], driver_id: r[:driver_id], operator_driver_id: r[:operator_driver_id] } }
      ids
    end

    # insert_all! casts and quotes every value in Ruby (~1 ms a row; a trip's horizon is hundreds of rows), so Postgres casts
    # one JSON array instead (~5x faster). Every column written is a scalar; times go as UTC ISO 8601 to keep microseconds.
    # Ids come back in the order of `records`.
    def insert_rows(records)
      conn = TripOccurrence.connection
      cols = records.first.keys.map { conn.quote_column_name(it) }.join(", ")
      json = Oj.dump(records.map { |r| r.transform_values { |v| v.is_a?(Time) || v.is_a?(ActiveSupport::TimeWithZone) ? v.utc.iso8601(6) : v } }, mode: :compat)
      conn.exec_query(<<~SQL, "TripOccurrence Insert", [ json ]).rows.flatten
        INSERT INTO trip_occurrences (#{cols})
        SELECT #{cols} FROM jsonb_populate_recordset(NULL::trip_occurrences, $1::jsonb) WITH ORDINALITY AS r ORDER BY r.ordinality
        RETURNING id
      SQL
    end

    # The generator already kept what a person set on this run (layer 3), so its row is written as it is.
    # A calendar change skips or brings back a run (unless a person set its status, e.g. cancelled it).
    # A new driver, bus or time shows the run as New again in the Driver app.
    # A row whose values already match (a drawer edit saved them, only the digest is old) just gets the new digest: its
    # lock_version stays, so an Undo sent with it still works.
    def update(occ, row)
      attrs = row.to_h.except(:trip_id, :school_route_id, :date, :trip_run_id, :slot_no, :part)
      attrs[:status] = row.skip_reason ? "skipped" : "scheduled" if occ.removed? || ((occ.skipped? || occ.scheduled?) && !occ.overridden?(:status))
      return refresh_digest(occ, row) if same_values?(occ, attrs)

      attrs.merge!(Stamps.for(occ, attrs, now: @now))
      attrs[:driver_seen_at] = nil if DRIVER_SEES.any? { |k| occ.public_send(k) != attrs[k] }
      @bell.updated(occ, attrs)
      @touched << occ << { id: occ.id, date: occ.date, driver_id: attrs[:driver_id], operator_driver_id: attrs[:operator_driver_id] }
      bump(occ, attrs.merge(source_digest: row.digest))
      occ.id
    end

    def same_values?(occ, attrs)
      attrs.all? { |k, v| occ.public_send(k) == TripOccurrence.type_for_attribute(k.to_s).cast(v) }
    end

    def refresh_digest(occ, row)
      # update_all counts lock_version up by itself unless it is given.
      TripOccurrence.where(id: occ.id, date: occ.date).update_all(source_digest: row.digest, lock_version: Arel.sql("lock_version"))
      nil
    end

    # A real change moves the run's lock_version on, so a drawer opened before it gets 409 on its next action (rows left
    # alone keep theirs). Counted up in SQL: a drawer action does not take the trip's advisory lock.
    def bump(occ, attrs)
      TripOccurrence.where(id: occ.id, date: occ.date)
                    .update_all(attrs.merge(lock_version: Arel.sql("lock_version + 1"), updated_at: Time.current))
    end

    # Rows with something on them stay, marked removed, for a person to look at (and come back with it when the run is made
    # again); others go. Something = an issue, a hand change, a cancel, or records pointing at the run (records).
    def remove(occ, has_records)
      @bell.removed(occ)
      @touched << occ
      if has_records || occ.issue? || occ.overridden_fields.any? || occ.cancelled?
        bump(occ, status: "removed")
      else
        OccurrenceStatusChange.where(occurrence_id: occ.id, occurrence_date: occ.date).delete_all
        occ.delete
      end
      occ.id
    end

    # Tables that point at a run and can be filled before it starts: the Driver app's Edit Route and actions (marks, stop
    # events, leg events), office notes and attendance, a driver report.
    RECORDS = [ OccurrencePassenger, OccurrencePassengerEvent, OccurrenceStopEvent, OccurrenceLegEvent, DriverAppAction, OccurrenceNote, OccurrenceDriverReport, OccurrenceDisposal ].freeze

    # Ids of the runs that have records pointing at them.
    def with_records(runs)
      return Set.new if runs.empty?

      keys = runs.map { [ it.id, it.date ] }
      RECORDS.each_with_object(Set.new) do |model, found|
        found.merge(model.where([ :occurrence_id, :occurrence_date ] => keys).distinct.pluck(:occurrence_id))
      end
    end

    def lock_key(source) = self.class.lock_key(source.class, source)
  end
end
