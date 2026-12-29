# Which Days of Edit Trip (V9-C1): whether an edit may start on the date, or be for that date only. Asked by the save
# (Trips::SaveFrom, which raises it) and by the Changes box (Trips::ChangesPreview, which shows it).
module Trips
  class WhichDays
    # attributes: the edit (symbols). from: nil = no date sent.
    def initialize(trip, attributes, from:, one_day:)
      @trip = trip
      @attributes = attributes
      @from = from
      @one_day = one_day
    end

    # [field, message] of what is wrong; nil when all is well.
    def error = one_off_error || (date_error if repeats?)

    def check!
      field, message = error
      raise ApplicationService::Error.new(message, field:) if field
    end

    def repeats? = @trip.recurring? && !@trip.dry_run?

    # From Date / One Day are for a trip that repeats, before and after the edit. A date on a one-off trip is left out.
    def one_off_error
      return unless @one_day || (@from && @trip.recurring?)
      return if repeats? && @attributes.fetch(:days, @trip.days).compact_blank.any? && @attributes[:end_mode].to_s != "none"

      [ @one_day ? :one_day : :from, "This trip runs once, so its changes have no From Date or One Day. Save it without a date" ]
    end

    def date_error
      from = @from || Date.current
      if from < Date.current then [ :from, "#{day(from)} has passed. Pick today or a later date" ]
      elsif @one_day && other_days?(from) then [ :one_day, "The days a trip runs on change from a date on, not for one day. Pick From Date" ]
      elsif @one_day && other_end? then [ :one_day, "The end of the series is not a change for one day. Pick From Date, or leave the end as it was" ]
      elsif @one_day && other_start? then [ :one_day, "The start of the series is not a change for one day. Pick From Date, or leave the start as it was" ]
      elsif @one_day && !runs_on?(from) then [ :from, "The trip does not run on #{day(from)}. Pick a day it runs" ]
      elsif @from && !@one_day && @trip.last_date && from > @trip.last_date
        [ :from, "The trip ends on #{day(@trip.last_date)}. Pick that date or an earlier one" ]
      end
    end

    def other_days?(date)
      @attributes.key?(:days) && @attributes[:days].compact_blank.map(&:to_i).sort != @trip.revision_on(date).days.sort
    end

    # Another start of the series than the trip has; the form may send the one it has along.
    def other_start? = @attributes.key?(:starts_on) && cast(:starts_on) != @trip.starts_on

    # Another end of the series than the trip has; the form may send the one it has along.
    def other_end?
      mode = @attributes[:end_mode].presence&.to_s || @trip.end_mode
      return true if mode != @trip.end_mode

      field = { "date" => :ends_on, "count" => :occurrence_count }[mode]
      field && @attributes.key?(field) && cast(field) != @trip[field]
    end

    private

    def cast(field) = Trip.type_for_attribute(field).cast(@attributes[field])
    def runs_on?(date) = Calendars::Context.for(@trip.company, from: date, to: date).trip_dates(@trip, date, date).any?
    def day(date) = Company.date_text(date)
  end
end
