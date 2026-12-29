# The first day of the changes drivers know about (V9-D1 / D2): the first date on or after `from_on` with a run that is not cancelled.
# Told changes of one trip or route that start on the same day are one Day: the driver has one What Changed page and one Got
# It for them (the latest one's id), against the trip as it was before the first of them. A change still to be sent is not
# there yet; one saved while the trip had no driver is, for whoever drives it later.
#   FirstDays.call(scope, dates) → [Day], earliest first
module RouteChanges
  class FirstDays < ApplicationService
    # How far after from_on the first run is looked for (the runs before it cancelled).
    WITHIN = 31.days
    NOT_DRIVEN = %w[cancelled removed skipped].freeze

    Day = Data.define(:changes, :date, :runs) do
      delegate :id, :title, :trips, :one_day, :created_by, to: :change
      def change = changes.last
      # When the drivers were told (a trip without a driver then: when it was saved).
      def at = change.driver_sent_at || change.created_at
      def base = changes.first.base
      def runs_of(member) = runs.select { RouteChanges.member_of(it) == member }
      def members = runs.group_by { RouteChanges.member_of(it) }.except(nil)
      def row(member) = trips.find { it.member == member }
      # Got It, or told by the office, for the latest edit.
      def knows?(member) = row(member)&.knows? || false
      # 5 PM the day before: from then on the office hears of a driver who has not seen it.
      def chase_from = [ (date - 1).in_time_zone + REMIND_AT, at ].max
    end

    # scope: RouteChanges to look at; dates: first days wanted.
    def initialize(scope, dates)
      @scope = scope
      @dates = dates
    end

    def call
      changes = @scope.for_drivers.where(from_on: (@dates.begin - WITHIN)..@dates.end).order(:id)
                      .includes(:created_by, trips: %i[driver operator_driver told_by], trip: :client, school_route: { plan: { school: :client } }).reject { nothing_new?(it) }
      return [] if changes.empty?

      first = first_dates(changes.map(&:id))
      groups = changes.group_by { [ it.trip_id, it.school_route_id, first[it.id] ] }.select { |(_, _, date), _| date && @dates.cover?(date) }
      return [] if groups.empty?

      runs = runs_of(groups.keys)
      groups.map { |key, list| Day.new(changes: list, date: key.last, runs: runs[key] || []) }.sort_by { [ it.date, it.runs.first&.starts_at || it.at, it.id ] }
    end

    private

    # Put back to what the driver knew: only the riders or parents had something to hear.
    def nothing_new?(change) = change.driver_sent_at.nil? && Diff.call(change.base, change.shape_now).items.empty?

    # { change id => date }
    def first_dates(ids)
      TripOccurrence.unscoped.joins(<<~SQL.squish)
        JOIN route_changes c ON c.company_id = trip_occurrences.company_id
         AND (c.trip_id = trip_occurrences.trip_id OR c.school_route_id = trip_occurrences.school_route_id)
         AND trip_occurrences.date BETWEEN c.from_on AND c.from_on + CASE WHEN c.one_day THEN 0 ELSE #{WITHIN.in_days.to_i} END
      SQL
        .where(c: { id: ids }, date: (@dates.begin - WITHIN)..@dates.end).where.not(status: NOT_DRIVEN).group("c.id").minimum(:date)
    end

    def runs_of(keys)
      base = TripOccurrence.where.not(status: NOT_DRIVEN)
      dates = keys.map(&:last).uniq
      base.where(trip_id: keys.filter_map(&:first), date: dates).or(base.where(school_route_id: keys.filter_map(&:second), date: dates))
          .includes(:driver, :operator_driver, :vehicle, :stop_events, :trip, trip_revision: :stops, trip_run: :times, school_route: { plan: :school }).order(:starts_at, :id).group_by { [ it.trip_id, it.school_route_id, it.date ] }
    end
  end
end
