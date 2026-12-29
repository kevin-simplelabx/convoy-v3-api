# The Changes box of Edit Trip (V9-C2): what the people on the bus would hear about if the form was saved now, from when, and
# who is told when. The form's edit is put on the trip in memory only (never saved; the form may still be incomplete) and compared
# as the save does (RouteChanges::Shape, Diff), so both give the same list.
module Trips
  class ChangesPreview < ApplicationService
    LOOK_AHEAD = 60 # days
    # Files are not part of the list, and would be uploaded by being assigned.
    FILES = %i[photos_attributes attachments_attributes].freeze
    # The trip's own fields that are not office details: which days it runs.
    DATES = %w[starts_on ends_on end_mode occurrence_count updated_at lock_version].freeze

    # opened_on: the date the trip was opened on (the default From Date).
    def initialize(trip:, attributes:, from: nil, one_day: false, opened_on: nil)
      @trip = trip
      @attributes = without_files(attributes.to_h.deep_symbolize_keys).except(:lock_version)
      @given = from
      @one_day = one_day
      @opened_on = opened_on
    end

    def call
      @days = WhichDays.new(@trip, @attributes, from: @given, one_day: @one_day)
      @from = @given || (@days.repeats? ? default_from : Date.current)
      Trip.transaction(requires_new: true) do
        @edited = edited
        @diff = RouteChanges::Diff.call(shape(source), RouteChanges::Shape.of(@edited))
        @result = { changes: RouteChangeText.lines(@diff.items), which_days: (which_days if @days.repeats? && @edited.recurring?), tell: (tell if @diff.items.any?),
                    every_date_fields: office_fields }
        raise ActiveRecord::Rollback
      end
      @result
    end

    private

    # Trip.on_revision keeps the object: the edit goes onto a copy read again.
    def edited
      trip = Trip.includes(*Trip::FULL_INCLUDES).find(@trip.id)
      trip = trip.on_revision(trip.trip_revisions.find { it.id == source.id })
      attrs = TripRevisions::Ids.call(@one_day ? @attributes.except(:starts_on, :end_mode, :ends_on, :occurrence_count) : @attributes, trip.trip_revision)
      trip.assign_attributes(attrs)
      @changed = trip.changed
      trip.valid? # fills in what the save works out (the start from stop 1, a shuttle's from its first run)
      trip
    end

    # What the save compares with: the trip in force on the date (its one-day change included for One Day).
    def source
      @source ||= if !@days.repeats? then @trip.trip_revision
      else @one_day ? @trip.revision_on(@from) : @trip.revision_in_force(@from)
      end
    end

    def shape(revision) = RouteChanges::Shape.of(@trip.on_revision(revision))

    # The date it was opened on when that is to come, else its next run after today.
    def default_from
      return @opened_on if @opened_on && @opened_on > Date.current

      calendar.trip_dates(@trip, Date.current + 1, Date.current + LOOK_AHEAD).first || (Date.current + 1)
    end

    def which_days
      field, message = @days.error
      one_day_allowed = !(@days.other_days?(@from) || @days.other_start? || @days.other_end?)
      { from: @from, one_day: @one_day, min: Date.current, default_from:, one_day_allowed:, first_run: first_run, until: field ? nil : last_date,
        back_on: (calendar.trip_dates(@trip, @from + 1, @from + LOOK_AHEAD).first if @one_day), error: field && { field:, message: } }
    end

    # The first run with the change: on its new days, not started, not cancelled.
    def first_run
      return @edited.starts_on unless @days.repeats?

      @first_run ||= begin
        cancelled = TripOccurrence.where(trip_id: @trip.id, date: @from..@from + LOOK_AHEAD).group(:date).having("bool_and(status = 'cancelled')").pluck(:date)
        last = @edited.last_date
        dates = @one_day ? [ @from ] : (@from..@from + LOOK_AHEAD)
        dates.find { |d| calendar.pattern_runs_on?(@edited, d, days: @edited.days) && cancelled.exclude?(d) && (last.nil? || d <= last) && starts_at(d) > Time.current } || @from
      end
    end

    def last_date
      return @from if @one_day

      later = @trip.trip_revisions.select { it.normal? && it.valid_from > @from }.map(&:valid_from).min
      later ? later - 1 : @edited.last_date
    end

    def calendar = @calendar ||= Calendars::Context.for(@trip.company, from: [ @from || Date.current, Date.current ].min, to: [ @from || Date.current, Date.current ].max + LOOK_AHEAD)
    def starts_at(date) = date.in_time_zone + (@edited.start_time || 0).minutes

    # Who is told and until when. drivers: of its runs today; a new bus in the same edit brings its own driver, who gets "New trip".
    def tell
      audience = RouteChanges::Audience.new(RouteChange.new(trip: @trip, from_on: @days.repeats? ? first_run : @trip.starts_on, one_day: false, base: {}))
      { before: before, last_working_day_at: RouteChanges.last_working_day_at(before.to_date), at_once: on_the_road?,
        driver: { count: audience.drivers.size, names: audience.driver_names }, others: }
    end

    # A one-off moved to a later date is told before its old one.
    def before
      return starts_at(first_run) if @days.repeats? || @trip.starts_on >= @edited.starts_on

      @trip.starts_on.in_time_zone + (@trip.start_time || 0).minutes
    end

    # school_run parents have no Convoy App link: counted, not messaged.
    def others
      if @edited.school_run? then { who: "parents", families: @diff.families, messaged: false } if @diff.families.positive?
      elsif @edited.corporate_shuttle? then { who: "riders", families: nil, messaged: true } if @diff.for_riders.any?
      end
    end

    # A run under way today follows the new route: its driver is told at once.
    def on_the_road?
      date = @days.repeats? ? @from : @trip.starts_on
      date == Date.current && TripOccurrence.where(trip_id: @trip.id, date:, status: "scheduled", ended_at: nil).exists?([ "starts_at <= :now OR started_at IS NOT NULL", { now: Time.current } ])
    end

    # Client, guest, requestor, billing...: they change on every date, also beside a dated change.
    def office_fields
      fields = @changed - DATES
      fields << "client_end_customer_id" if @edited.client_end_customer_id != @trip.client_end_customer_id
      fields << "bill_to" if @edited.bill_to != @trip.bill_to
      fields.uniq
    end

    def without_files(value)
      case value
      when Hash then value.except(*FILES).transform_values { without_files(it) }
      when Array then value.map { without_files(it) }
      else value
      end
    end
  end
end
