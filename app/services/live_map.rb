# Live Map: every bus now — on a trip, available or offline — from the last report of its device, the run it is on and
# what was recorded at the stops so far.
module LiveMap
  # No report for this long = Offline (trip state and device status; the bus stays on the map at its last position, V5-D2).
  OFFLINE_AFTER = 10.minutes
  # Offline longer than this: the last position is no longer drawn on the map (`on_map: false`); the bus stays in the list.
  MAP_CUT = 72.hours
  # ETA to the next point: straight line at this speed (until a routing engine gives road times).
  ETA_SPEED_KMH = 30
  # Runs of these statuses are not driven.
  NOT_DRIVEN = %w[cancelled removed skipped].freeze

  module_function

  # Runs of the vehicles around a time (yesterday and today, for runs past midnight), with what the board needs.
  def runs_around(vehicle_ids, now)
    TripOccurrence.where(vehicle_id: vehicle_ids, date: (now.to_date - 1)..now.to_date).where.not(status: NOT_DRIVEN)
                  .includes(:client, :driver, :operator_driver, :vehicle, :stop_events, trip: [], trip_revision: :stops, trip_run: :times,
                                                                                         school_route: [ :stops, { plan: :school } ])
                  .order(:starts_at).to_a
  end

  # The run a vehicle is on at a time: started (by the driver, or its start time passed) and not ended.
  def run_now(runs, now) = runs.find { |r| (r.started_at || r.starts_at) <= now && r.ends_at > now && r.ended_at.nil? && !r.missed_run?(now) }

  # The Driver app account a run's bus reports through (V6-B2): the run's driver when the bus's last report came from a phone;
  # nil for a GPS tracker, no report, or a driver with no Driver app account.
  def phone_account(occ)
    lp = occ.vehicle&.live_position
    return unless lp&.source == "phone"

    (occ.driver || occ.operator_driver)&.driver_account_id
  end

  # The ring of a run's bus now (Live Ops, Ops Control): DeviceStatus.ring from its last position and its driver's report.
  # reports: DriverReports loaded for many runs at once (else loaded for this one).
  def run_ring(occ, now, reports: nil)
    lp = occ.vehicle&.live_position
    account = phone_account(occ)
    report = (reports || DriverReports.new([ account ]))[account]
    DeviceStatus.ring(lp&.device_status, lp&.recorded_at, now, report:)
  end

  def eta_minutes(from, to) = (Geo.metres(from, to) / 1000.0 / ETA_SPEED_KMH * 60).ceil

  # A run's planned minute (after midnight of its date) as a time.
  def at_minute(occ, minute) = minute && (occ.date.in_time_zone + minute.minutes)
end
