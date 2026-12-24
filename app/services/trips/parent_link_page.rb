# What a Parent Tracking Link shows (V6-D1, public): worked out from today's run of the trip × slot and its live GPS only,
# never from the clock or a guessed position. Call inside the link's company and time zone.
#   on_the_way / running — the run started in the Driver app (On the Way) and is not ended (Force End included); running
#                          once a stop is departed. Bus, driver's customer name, end time and the road line of that run
#                          (a replacement bus shows by itself); position only from this run's live GPS < 10 min old.
#   no_gps               — the same with no usable position (phase = on_the_way | running).
#   idle                 — no run on the road: next = the next run not started (cancelled, removed and ended runs
#                          skipped), or nil when there is none within the horizon.
# Never stop names, pins, times or riders.
module Trips
  class ParentLinkPage < ApplicationService
    FRESH = 10.minutes

    def initialize(link, now: Time.current)
      @link = link
      @now = now
    end

    def call
      trip = @link.trip
      base = { link_type: "series", company: @link.company.name, title: trip.title, kind: trip.kind_name, direction: trip.direction,
               valid_until: @link.valid_until, updated_at: @now, powered_by: "CONVOY" }
      occ = on_the_road
      return base.merge(state: "idle", next: next_run) unless occ

      phase = occ.stop_events.any?(&:departed_at) ? "running" : "on_the_way"
      position = position_of(occ)
      base.merge(state: position ? phase : "no_gps", phase:, date: occ.date, start_time: occ.start_time_hm, end_time: occ.end_time_hm,
                 ends_at: occ.ends_at, vehicle: vehicle_of(occ), driver: occ.decorate.customer_driver_info&.dig(:name), position:,
                 line: ParentLinkLine.call(@link))
    end

    private

    def runs = TripOccurrence.where(trip_id: @link.trip_id, trip_run_id: @link.trip_run_id, slot_no: @link.slot_no).scheduled

    def today = @now.to_date

    def on_the_road
      runs.where(date: today).where.not(started_at: nil).where(ended_at: nil)
          .includes(:stop_events, :driver, :operator_driver, vehicle: [ :live_position, :vehicle_type ]).order(:part).first
    end

    def next_run
      occ = runs.where(date: today..).where(started_at: nil, ended_at: nil).order(:date, :start_time, :part).first
      occ && { date: occ.date, start_time: occ.start_time_hm, direction: @link.trip.direction }
    end

    def vehicle_of(occ)
      v = occ.vehicle or return nil
      { plate: v.plate, seats: v.seats, picture: v.decorate.default_picture }
    end

    # This run's own report, < 10 min old, precise and not mocked, from a device that is not Off Shift, Offline or Location
    # Off (LiveMap ring); else nil.
    def position_of(occ)
      lp = occ.vehicle&.live_position
      return unless lp && lp.occurrence_id == occ.id && lp.occurrence_date == occ.date && lp.recorded_at > @now - FRESH
      return if lp.approximate || lp.mock
      return if LiveMap.run_ring(occ, @now)[:status].in?(%w[off_shift offline location_off])

      { lat: lp.lat, lng: lp.lng, heading: lp.heading, recorded_at: lp.recorded_at }
    end
  end
end
