# Save Time over a whole one-off trip: the trip itself moves, not one run. Its start and end and every stop time move by the
# same minutes; the flight time stays. Shifts set on its run by This Date Only are dropped, so it takes the new time. Goes
# through Trips::Save: the trip's own checks apply and its run is synced. A repeating trip moves from a date: Trips::SaveFrom
# with the same `attributes` (Occurrences::Edit#change_from_here!).
module Trips
  class MoveTime < ApplicationService
    # Drops the This Date Only shifts (and their why, V5-A2) of these runs: each takes its trip's time again on the next Sync.
    def self.drop_shifts!(runs)
      runs = runs.where("'shift_minutes' = ANY(overridden_fields)").to_a
      runs.each do |occ|
        occ.update!(shift_minutes: 0, overridden_fields: occ.overridden_fields - %w[shift_minutes], source_digest: nil)
      end
      OccurrenceTimeChange.clear(runs)
    end

    # What Trips::Save needs to move the trip (standing on the revision to move) by the minutes.
    def self.attributes(trip, minutes)
      start = trip.start_time + minutes
      raise Error.new("#{trip.title} would start on another day. Pick a time on the same day", field: :start_time) unless (0...1440).cover?(start)

      stops = trip.stops.select(&:scheduled_time).map { { id: it.line_id, scheduled_time: it.scheduled_time + minutes } }
      { start_time: start, end_time: trip.end_time + minutes, stops_attributes: stops }
    end

    def initialize(trip:, minutes:, user:)
      @trip = trip
      @minutes = minutes
      @user = user
    end

    def call
      raise Error.new("The new time is the same as now. Pick a different time", field: :start_time) if @minutes.zero?

      Trip.transaction do
        self.class.drop_shifts!(TripOccurrence.where(trip_id: @trip.id, starts_at: Time.current..))
        Save.call(trip: @trip, attributes: self.class.attributes(@trip, @minutes), user: @user)
      end
    end
  end
end
