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
    # until: the last date the edit covers (nil = as long as the trip runs). split: a new revision was made.
    Result = Data.define(:trip, :contact, :from, :until, :one_day, :split, :moved_runs, :kept_runs)

    def initialize(trip:, attributes:, user:, from: nil, one_day: false, save_contact: nil)
      @trip = trip
      @attributes = attributes.to_h.deep_symbolize_keys
      @user = user
      @from = from || Date.current
      @given = !from.nil?
      @one_day = one_day
      @save_contact = save_contact
      @files = []
    end

    def call
      Trip.transaction do
        Occurrences::Sync.lock!(trips: [ @trip ])
        # Read again under the lock: another save may just have made a revision.
        @trip = Trip.with_discarded.includes(*Trip::FULL_INCLUDES).find(@trip.id)
        next save_office if (@attributes.keys & SHAPE_KEYS).empty?

        @trip.recurring? && !@trip.dry_run? ? save_dated : save_whole
      end.tap { copy_files }
    end

    private

    def save_office
      saved = Save.call(trip: @trip, attributes: @attributes, user: @user, save_contact: @save_contact)
      Result.new(saved.trip, saved.contact, @from, nil, false, false, [], [])
    end

    def save_whole
      follow = TripRevisions::Follow.new(@trip, @trip.starts_on)
      saved = Save.call(trip: @trip, attributes: @attributes, user: @user, save_contact: @save_contact)
      runs = follow.call(reread(@trip.trip_revision))
      Result.new(saved.trip, saved.contact, saved.trip.starts_on, nil, false, false, runs[:moved], runs[:kept])
    end

    def save_dated
      check_date!
      follow = TripRevisions::Follow.new(@trip, @from)
      starts_on = @trip.starts_on
      source = @one_day ? @trip.revision_on(@from) : @trip.revision_in_force(@from)
      before = TripRevisions::Document.of(reread(source))
      @starts = { nil => source.start_time }.merge(source.runs.to_h { [ it.line_id, it.start_time ] })
      target = target_for(source)
      saved = Save.call(trip: @trip.on_revision(target), attributes: TripRevisions::Ids.call(attributes, target), user: @user, save_contact: @save_contact, sync: false)
      now = reread(target)
      kept = settle(source, now, TripRevisions::Document.diff(before, TripRevisions::Document.of(now)))
      # Past runs keep what they were; the first date moved = the trip's history may have to be made.
      Occurrences::Sync.call(trips: [ @trip.id ], from: saved.trip.starts_on == starts_on ? Date.current : nil)
      runs = follow.call(kept)
      done = Trip.with_discarded.includes(:trip_revisions).find(@trip.id)
      Result.new(done.on_revision(done.trip_revisions.find { it.id == kept.id }), saved.contact, @from, last_date(done), @one_day, kept.id != source.id,
                 runs[:moved], runs[:kept])
    end

    # A one-day change keeps the weekdays of the days around it; the end of the series is never its own.
    def attributes = @one_day ? @attributes.except(:days, :starts_on, :end_mode, :ends_on, :occurrence_count) : @attributes

    def check_date!
      raise Error.new("#{Company.date_text(@from)} has passed. Pick today or a later date", field: :from) if @from < Date.current
      if @one_day
        ctx = Calendars::Context.for(@trip.company, from: @from, to: @from)
        return if ctx.trip_dates(@trip, @from, @from).any?

        raise Error.new("The trip does not run on #{Company.date_text(@from)}. Pick a day it runs", field: :from)
      elsif @given && @trip.last_date && @from > @trip.last_date
        raise Error.new("The trip ends on #{Company.date_text(@trip.last_date)}. Pick that date or an earlier one", field: :from)
      end
    end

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
