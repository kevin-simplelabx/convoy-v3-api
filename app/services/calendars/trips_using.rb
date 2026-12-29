# Settings > Calendars > Trips Using This Calendar: the recurring trips that picked a calendar, with the runs the
# calendar (and public holidays) skip in a year.
module Calendars
  class TripsUsing < ApplicationService
    # company: whose trips (a built-in calendar has none of its own; default the calendar's company).
    def initialize(calendar:, year:, company: nil)
      @calendar = calendar
      @company = company || calendar.company
      @from = Date.new(year)
      @to = @from.end_of_year
    end

    def call
      trips = @calendar.using_trips.recurring.includes(:client, :parties, :trip_revisions).order(:title).sort_by { [ it.start_time, it.title ] }
      context = Context.for(@company, from: @from, to: @to)
      trips.map do |trip|
        skips = context.trip_skips(trip, @from, @to)
        { trip: trip.decorate, runs_skipped: skips.size, skipped: skips.map { |date, reason| { date:, reason: } } }
      end
    end
  end
end
