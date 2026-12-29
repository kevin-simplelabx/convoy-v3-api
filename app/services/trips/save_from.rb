# Saves an edit of a trip from a date on, or for one date (V9-R2; prototype trip-changes.js `split`). One transaction, under the
# trip's occurrence lock:
# 1. the revision to write (#target): the one in force itself when none of its runs came before the date ("from its first day
#    the whole trip changes"), else a copy of it that starts on the date; one_day: a copy for that date only;
# 2. Trips::Save on it: the trip's own checks; its runs from the date are synced (bus of the day, cancelled dates stay);
# 3. an edit with nothing the people on the bus need to hear about (Document.route?: price, vehicles, attendant, a pin) has no
#    date: it is written to every revision that still has runs to come, and the copy goes again;
# 4. today: runs on the road follow the new route (Follow), their time and bus stay.
# A later change already saved stays as it is: `until` says how far this one reaches. A trip that runs once, or a dry run, has one
# revision, edited in place. Office fields (client, guest, billing) are the trip's: they change on every date.
module Trips
  class SaveFrom < ApplicationService
    # What a revision holds, and the kind, whose rules reach into it. An edit without any of these is the trip's own.
    SHAPE_KEYS = [ *TripRevision::COLUMNS.map(&:to_sym), *TripShape::NESTED.map { :"#{it}_attributes" }, :before_order, :price_table, :kind ].freeze
    # from: the date saved on; first_run: the first run on or after it. until: the last date the edit covers (nil = as long as the trip runs). split: a new revision was made.
    # route: something the people on the bus need to hear about changed (Document.route?); else the edit is for every date.
    Result = Data.define(:trip, :contact, :from, :first_run, :until, :one_day, :split, :route, :moved_runs, :kept_runs, :route_change) do
      def initialize(first_run: nil, until: nil, one_day: false, split: false, route: false, moved_runs: [], kept_runs: [], route_change: nil, **) = super
    end

    FIRST_RUN_WITHIN = 60 # days

    # tell: when the people on the bus hear about it (RouteChanges::TellTimes; {} = the defaults): writes a route change (V9-R3).
    # nil: none (a dry run's answers); the driver then hears from RunNotifications as before.
    def initialize(trip:, attributes:, user:, from: nil, one_day: false, save_contact: nil, tell: nil)
      @trip = trip
      @attributes = attributes.to_h.deep_symbolize_keys
      @user = user
      @from = from || Date.current
      @given = !from.nil?
      @one_day = one_day
      @save_contact = save_contact
      @tell = tell&.to_h
      @files = []
    end

    def call
      Trip.transaction do
        Occurrences::Sync.lock!(trips: [ @trip ])
        # Read again under the lock: another save may just have made a revision.
        @trip = Trip.with_discarded.includes(*Trip::FULL_INCLUDES).find(@trip.id)
        WhichDays.new(@trip, @attributes, from: (@from if @given), one_day: @one_day).check!
        next save_office unless shape_edit?

        @trip.recurring? && !@trip.dry_run? ? save_dated : save_whole
      end.tap do |result|
        copy_files
        RouteChanges::Tell.later(result.route_change) if result.route_change
      end
    end

    private

    # A one-off's date moves its one run; a series' start and end are the trip's own.
    def shape_edit? = @attributes.keys.intersect?(SHAPE_KEYS) || (!@trip.recurring? && @attributes.key?(:starts_on))

    def save_office
      saved = Save.call(trip: @trip, attributes: @attributes, user: @user, save_contact: @save_contact)
      Result.new(trip: saved.trip, contact: saved.contact, from: @from)
    end

    def save_whole
      follow = TripRevisions::Follow.new(@trip, @trip.starts_on)
      before = TripRevisions::Document.of(@trip.trip_revision)
      shape = RouteChanges::Shape.of(@trip) if tell?
      moved = @trip.starts_on
      saved = Save.call(trip: @trip, attributes: @attributes, user: @user, save_contact: @save_contact, sync: false)
      sync(from: nil)
      now = reread(@trip.trip_revision)
      runs = follow.call(now)
      route = moved != saved.trip.starts_on || route?(TripRevisions::Document.diff(before, TripRevisions::Document.of(now)))
      change = record(shape, saved.trip.starts_on, runs) if route
      @bell.flush
      Result.new(trip: saved.trip, contact: saved.contact, from: saved.trip.starts_on, first_run: saved.trip.starts_on, route:, route_change: change, **runs_of(runs))
    end

    def save_dated
      follow = TripRevisions::Follow.new(@trip, @from)
      starts_on = @trip.starts_on
      source = @one_day ? @trip.revision_on(@from) : @trip.revision_in_force(@from)
      old = reread(source)
      before = TripRevisions::Document.of(old)
      shape = RouteChanges::Shape.of(old.trip) if tell?
      @starts = { nil => source.start_time }.merge(source.runs.to_h { [ it.line_id, it.start_time ] })
      target = target_for(source)
      saved = Save.call(trip: @trip.on_revision(target), attributes: TripRevisions::Ids.call(attributes, target), user: @user, save_contact: @save_contact, sync: false)
      now = reread(target)
      changes = TripRevisions::Document.diff(before, TripRevisions::Document.of(now))
      kept = settle(source, now, changes)
      # Past runs keep what they were; the first date moved = the trip's history may have to be made.
      sync(from: saved.trip.starts_on == starts_on ? Date.current : nil)
      runs = follow.call(kept)
      done = Trip.with_discarded.includes(:trip_revisions).find(@trip.id)
      first = first_run(done, kept, runs)
      change = record(shape, first, runs) if route?(changes)
      @bell.flush
      Result.new(trip: done.on_revision(done.trip_revisions.find { it.id == kept.id }), contact: saved.contact, from: @from, first_run: first,
                 until: last_date(done), one_day: @one_day, split: kept.id != source.id, route: route?(changes), route_change: change, **runs_of(runs))
    end

    def runs_of(runs) = { moved_runs: runs[:moved], kept_runs: runs[:kept] }
    def route?(changes) = changes.keys.any? { TripRevisions::Document.route?(it) }

    def tell? = !@tell.nil? && !@trip.dry_run?

    # The driver's bell lines wait for the route change, which may say it better or later (RunNotifications).
    def sync(from:)
      @bell = DriverApp::RunNotifications.new
      Occurrences::Sync.call(trips: [ @trip.id ], from:, bell: @bell)
    end

    # The change for the people on the bus; nil when there is nothing they need to hear.
    def record(shape, first, runs)
      return unless shape

      trip = Trip.with_discarded.includes(:trip_revisions).find(@trip.id)
      RouteChanges::Record.call(source: "trip_edit", trip:, base: shape, from: first, one_day: @one_day, tell: @tell.presence, on_road: runs[:moved].any?, user: @user)
    end

    # The first run with the change: today's while it is on the road or still to come, else the next one (the date itself when
    # none is near).
    def first_run(trip, revision, runs)
      return @from if runs[:moved].any?

      stored = TripOccurrence.scheduled.where(trip_id: trip.id, trip_revision_id: revision.id, date: @from..).where("starts_at > ?", Time.current).minimum(:date)
      stored || Calendars::Context.for(trip.company, from: @from, to: @from + FIRST_RUN_WITHIN).trip_dates(trip, @from, @from + FIRST_RUN_WITHIN).first || @from
    end

    # A one-day change keeps the weekdays of the days around it and the series its start and end (WhichDays refuses others).
    def attributes = @one_day ? @attributes.except(:days, :starts_on, :end_mode, :ends_on, :occurrence_count) : @attributes

    # The revision the edit is written on.
    def target_for(source)
      return source if source.one_day? == @one_day && !runs_before?(source)

      # Its first runs of the day have started: it keeps them, the edit takes its place from now on.
      source.update!(superseded_at: Time.current) if source.one_day? == @one_day && source.valid_from >= @from
      new = TripRevisions::Copy.call(source, valid_from: [ @from, @trip.starts_on ].max, one_day: @one_day, user: @user)
      @files += new.copied_files
      reread(new)
    end

    # Has the revision a run that keeps it: before the date, or started?
    def runs_before?(source)
      TripOccurrence.where(trip_id: @trip.id, trip_revision_id: source.id, date: ...@from).exists? || started_runs(source).exists? ||
        (!@one_day && dates_before?(source))
    end

    # Run dates between the revision's start and the date that have no stored run yet (past the horizon).
    def dates_before?(source)
      from = [ source.valid_from, @trip.starts_on, Date.current ].max
      from < @from && Calendars::Context.for(@trip.company, from:, to: @from).trip_dates(@trip, from, @from - 1).any? { @trip.revision_in_force(it) == source }
    end

    # The revision that has the edit in the end; the trip's other revisions get what has no date of its own.
    def settle(source, target, changes)
      copied = target.id != source.id
      return drop(target, source) if copied && changes.empty?
      return dated(target, copied) if changes.keys.any? { TripRevisions::Document.route?(it) }

      still_to_run.each { @files += TripRevisions::Apply.call(diff: changes, from: target, to: reread(it)) unless it.id == target.id }
      copied ? drop(target, source) : target
    end

    def dated(target, copied)
      drop_shifts(target)
      end_by_date(target) if copied && !@one_day
      twin = twin_of(target, copied)
      twin && TripRevisions::Document.diff(TripRevisions::Document.of(reread(twin)), TripRevisions::Document.of(target)).empty? ? drop(target, twin) : target
    end

    # The revision that would cover this one's dates without it: an edit put back to that (an Undo) leaves nothing behind.
    def twin_of(revision, copied)
      return if started_runs(revision).exists?

      others = Trip.with_discarded.includes(:trip_revisions).find(@trip.id).trip_revisions.select { it.normal? && it.id != revision.id }
      return TripRevision.in_force(others, @from) if @one_day

      others.select { it.valid_from < revision.valid_from }.max_by(&:valid_from) unless copied
    end

    # Takes a revision away again: the Sync that follows gives its runs to the one that covers them.
    def drop(revision, instead)
      TripRevisions::Copy.quietly { TripRevision.find(revision.id).destroy! }
      instead.update!(superseded_at: nil) if instead.superseded_at
      instead
    end

    # A new start replaces This Date Only times from the date on, as Every Run From does.
    def drop_shifts(target)
      runs = TripOccurrence.where(trip_id: @trip.id, starts_at: Time.current..)
      runs = @one_day ? runs.where(date: @from) : runs.where(date: @from..)
      moved = if @trip.corporate_shuttle? then target.runs.select { @starts[it.line_id] && @starts[it.line_id] != it.start_time }.map(&:line_id)
      else @starts[nil] == target.start_time ? [] : [ nil ] # its runs have no timing
      end
      MoveTime.drop_shifts!(runs.where(trip_run_id: moved)) unless moved.empty?
    end

    # End: After N times, split in two, ends on a date (as the prototype): the times already run count, with the old weekdays.
    def end_by_date(target)
      trip = Trip.find(@trip.id)
      return unless trip.ends_count?

      ctx = Calendars::Context.for(trip.company, from: trip.starts_on, to: @from + 10.years)
      left = trip.occurrence_count - ctx.trip_dates(trip, trip.starts_on, @from - 1).size
      last = ctx.nth_run_date(@from, days: target.days, count: left, skip_public_holidays: trip.skip_public_holidays, calendar_id: trip.calendar_id,
                                     calendar_ids: trip.school_calendar_ids)
      trip.update_columns(end_mode: "date", occurrence_count: nil, ends_on: last || trip.ends_on) # rubocop:disable Rails/SkipsModelValidations
    end

    def started_runs(revision) = TripOccurrence.where(trip_id: @trip.id, trip_revision_id: revision.id).where("starts_at <= ? OR started_at IS NOT NULL", Time.current)

    # The trip's revisions with a run from today on.
    def still_to_run
      list = Trip.with_discarded.includes(:trip_revisions).find(@trip.id).trip_revisions
      current = TripRevision.in_force(list.to_a, Date.current)
      list.select { it.superseded_at.nil? && (it.valid_from >= Date.current || it.id == current.id) }
    end

    def last_date(trip)
      return @from if @one_day

      later = trip.trip_revisions.select { it.normal? && it.valid_from > @from }.map(&:valid_from).min
      later ? later - 1 : trip.last_date
    end

    def reread(revision) = TripRevision.includes(*Trip::FULL_SHAPE).find(revision.id)

    def copy_files
      files = @files
      ActiveRecord.after_all_transactions_commit { TripRevisions::Files.copy(files) } if files.any?
    end
  end
end
