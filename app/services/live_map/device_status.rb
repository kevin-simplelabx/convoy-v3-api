# Device status of a position (V5-D2, Q11, R3): the same six as the GPS trackers. Worked out when a position arrives and stored
# with it (vehicle_live_positions, driver_locations); only Offline is worked out on read (`now`).
#   alarm   a tracker sent an alarm (SOS, overspeed, vibration, power cut). The phone sends none yet (SOS: backlog).
#   weak    no valid fix: accuracy worse than 100 m, Approximate location only, a mock location, a tracker with no fix or 0,0.
#   moving  2 km/h or faster, or (no speed from the phone) about 25 m moved since the previous fix, and more than its accuracy.
#   idle    stopped, engine on: a tracker's ignition (`acc`); without one, stopped while on a trip.
#   parked  stopped, engine off: a tracker's ignition off; without one, stopped and not on a trip.
#   offline nothing received for OFFLINE_AFTER (on read; NO_VEHICLE_OFFLINE_AFTER for drivers with no vehicle).
module LiveMap
  module DeviceStatus
    STATUSES = %w[moving parked idle weak alarm offline].freeze
    SOURCES = %w[phone tracker].freeze
    ALARMS = %w[sos overspeed vibration power_cut other].freeze
    MOVING_KMH = 2
    MOVED_M = 25
    # The previous fix counts for "moved" only when this recent.
    MOVED_WITHIN = 2.minutes
    WEAK_ACCURACY_M = 100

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
  end
end
