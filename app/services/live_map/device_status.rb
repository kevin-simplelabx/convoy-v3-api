# Device status of a position (V5-D2, Q11, R3): the same six as the GPS trackers. Worked out when a position arrives and stored
# with it (vehicle_live_positions, driver_locations); only Offline is worked out on read (`now`).
#   alarm   a tracker sent an alarm (SOS, overspeed, vibration, power cut). The phone sends none yet (SOS: backlog).
#   weak    no valid fix: accuracy worse than 100 m, Approximate location only, a mock location, a tracker with no fix or 0,0.
#   moving  2 km/h or faster, or (no speed from the phone) about 25 m moved since the previous fix, and more than its accuracy.
#   idle    stopped, engine on: a tracker's ignition (`acc`); without one, stopped while on a trip.
#   parked  stopped, engine off: a tracker's ignition off; without one, stopped and not on a trip.
#   offline nothing received for OFFLINE_AFTER (on read).
# A bus driven with the Driver app (and a driver with no vehicle) gets two more, worked out on read from the driver's Driver app
# report (V6-B2, `ring`; LiveMap::DriverReports): off_shift and location_off. GPS trackers never get them.
module LiveMap
  module DeviceStatus
    STATUSES = %w[moving parked idle weak alarm offline off_shift location_off].freeze
    SOURCES = %w[phone tracker].freeze
    ALARMS = %w[sos overspeed vibration power_cut other].freeze
    MOVING_KMH = 2
    MOVED_M = 25
    # The previous fix counts for "moved" only when this recent.
    MOVED_WITHIN = 2.minutes
    WEAK_ACCURACY_M = 100
    # On Shift and nothing from the phone (position or status message) for this long, with a push token registered: Location Off,
    # reason `app` (the app sends a status every 2 minutes while On Shift, Q9b).
    APP_SILENT_AFTER = 3.minutes
    # Location Off reasons the app reports (DriverAppStatus#loc). bg (only while using) and saver never change the ring (Q11).
    LOC_OFF = %w[perm svc signal].freeze
    LOC_OFF_REASONS = (LOC_OFF + %w[app]).freeze

    module_function

    def source(device) = device.gps_tracker? ? "tracker" : "phone"

    # point: { at, lat, lng, speed_kmh, accuracy_m, approximate, mock, gps_signal, acc, alarm_type }; prev: { at, lat, lng } or nil.
    def of(point, source:, on_trip:, prev: nil)
      return "alarm" if source == "tracker" && point[:alarm_type].present?
      return "weak" if weak?(point)
      return "moving" if moving?(point, prev)
      return (point[:acc] ? "idle" : "parked") if source == "tracker" && !point[:acc].nil?

      on_trip ? "idle" : "parked"
    end

    def weak?(point)
      point[:approximate] || point[:mock] || point[:gps_signal] == "none" || no_fix?(point) ||
        (point[:accuracy_m].present? && point[:accuracy_m].to_f > WEAK_ACCURACY_M)
    end

    # 0,0: a tracker with no fix.
    def no_fix?(point) = point[:lat].to_f.zero? && point[:lng].to_f.zero?

    def moving?(point, prev)
      return point[:speed_kmh].to_f >= MOVING_KMH unless point[:speed_kmh].nil?
      return false unless prev && prev[:at] < point[:at] && point[:at] - prev[:at] <= MOVED_WITHIN

      Geo.metres([ prev[:lat], prev[:lng] ], [ point[:lat], point[:lng] ]) >= [ MOVED_M, point[:accuracy_m].to_f ].max
    end

    # A tracker's alarm in our words (unknown kinds = other); a phone sends none.
    def alarm(value, source)
      return if source != "tracker" || value.blank?

      ALARMS.include?(value.to_s) ? value.to_s : "other"
    end

    # The status now: offline when the last thing received is `after` old (or nothing was ever received).
    def now(stored, last_at, now = Time.current, after: OFFLINE_AFTER) = last_at.nil? || last_at <= now - after ? "offline" : stored

    # The ring of a phone on read (V6-B2): { status:, location_off: { reason, since } | nil, off_shift_since: }. last_at = the
    # last position stored for it; report = the driver's LiveMap::DriverReports::Report (nil: a tracker, or no Driver app
    # account → the six tracker statuses). Order (Q12):
    #   off_shift     the driver is Off Shift (driver_shifts): wins over everything, even Offline;
    #   offline       nothing from the phone (position or status message) for OFFLINE_AFTER;
    #   location_off  nothing for APP_SILENT_AFTER while a push token is registered (reason app, since the last message), else
    #                 the last status message (received within OFFLINE_AFTER) says perm / svc / signal (since loc_since);
    #   the stored status of the last position (parked when the phone never sent one).
    def ring(stored, last_at, now = Time.current, report: nil)
      return { status: now(stored, last_at, now), location_off: nil, off_shift_since: nil } unless report
      return { status: "off_shift", location_off: nil, off_shift_since: report.shift_since } unless report.shift_on

      last = [ last_at, report.last_at ].compact.max
      return { status: "offline", location_off: nil, off_shift_since: nil } if last.nil? || last <= now - OFFLINE_AFTER

      off = location_off(report, last, now)
      { status: off ? "location_off" : (stored || "parked"), location_off: off, off_shift_since: nil }
    end

    def location_off(report, last, now)
      return { reason: "app", since: last } if report.push && last <= now - APP_SILENT_AFTER

      st = report.status
      { reason: st.loc, since: st.loc_since } if st && st.received_at > now - OFFLINE_AFTER && LOC_OFF.include?(st.loc)
    end
  end
end
