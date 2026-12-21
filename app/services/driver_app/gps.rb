# The Driver app's GPS profile, the same for every company (decided 26/10/2026; replaces the old per-company settings):
# best accuracy, a point every 5 s or 10 m moved, a heartbeat every 5 minutes when standing still, a 30 m geofence on each
# point. The server confirms an arrival when the bus is inside the circle and slow, or inside long enough.
module DriverApp
  module Gps
    PROFILE = { accuracy: "best", interval_seconds: 5, distance_filter_m: 10, heartbeat_seconds: 300, geofence_radius_m: 30,
                arrive_countdown_seconds: 10, leave_countdown_seconds: 10, after_trip_minutes: 15, max_points: 500,
                # On shift with no trip (V2 24/11/2026): precise warm-up after going on shift; a point per ~100 m, at most one a
                # minute; after idle_minutes within idle_radius_m the GPS chip goes off (OS geofence). The office hears from the
                # phone through the status message, POST /driver/status every status_seconds while On Shift (V6-B1).
                warm_up_seconds: 60, idle_distance_filter_m: 100, idle_interval_seconds: 60, idle_radius_m: 200, idle_minutes: 30,
                status_seconds: 120 }.freeze
    # "Still working?" reminders: local notifications on the phone, the numbers from here. The first one comes when the next trip is
    # more than next_trip_hours away and after_trip_minutes have passed; ignored ones repeat after gaps_minutes (the last gap repeats);
    # "I'm Still Working" mutes them for mute_minutes.
    SHIFT_REMINDER = { after_trip_minutes: 30, next_trip_hours: 5, gaps_minutes: [ 30, 30, 120, 240 ].freeze, mute_minutes: 120 }.freeze
    RADIUS_M = 30
    SLOW_KMH = 5
    DWELL_SECONDS = 15
    MAX_AGE = 48.hours

    module_function

    # Live Map's GPS signal from the phone's accuracy (metres).
    def signal(accuracy_m)
      return if accuracy_m.nil?

      if accuracy_m <= 20 then "good"
      elsif accuracy_m <= 50 then "fair"
      else "poor"
      end
    end
  end
end
