# Got It on What Changed (V9-D1). trip_id: the run it was tapped on (optional); seen_at: when, on the phone (kept offline and sent later).
# The first time stays. Taken from any driver of the change, also when the run was handed to another driver since.
module DriverApp
  class SeeRouteChange < ApplicationService
    def initialize(member:, id:, trip_id: nil, seen_at: nil)
      @member = member
      @id = id
      @trip_id = trip_id.presence
      @seen_at = seen_at
    end

    # { id, seen_at }
    def call
      at = time
      change = RouteChange.for_drivers.find(@id)
      run = run_of(change) or raise ActiveRecord::RecordNotFound, "Couldn't find the trip"
      change.with_lock { ::RouteChanges::Knows.seen!(change, key, run, at:) }
      Realtime.runs_changed([ { id: run.id, date: run.date, **{ driver_id: nil, operator_driver_id: nil }.merge(key) } ]) # their other phones
      Realtime.notifications_changed([ key ])
      { id: change.id, seen_at: RouteChangeTrip.find_by!(route_change_id: change.id, **key).seen_at }
    end

    private

    def key = DriverNotification.member_key(@member)

    # This driver's run with the change: the one named, else their first.
    def run_of(change)
      runs = Runs.scope(@member).where(change.trip_id ? { trip_id: change.trip_id } : { school_route_id: change.school_route_id }).where(date: change.first_day_range)
      @trip_id ? runs.find_by(id: @trip_id) : runs.order(:starts_at).first
    end

    def time
      @seen_at.present? ? Time.zone.iso8601(@seen_at.to_s) : Time.current
    rescue ArgumentError
      raise Error.new("The time the app sent is not valid. Update the app and try again", code: "invalid", field: :seen_at, details: { seen_at: [ "is not a time" ] })
    end
  end
end
