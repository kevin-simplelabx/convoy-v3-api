# A run's standby: the trip's Standby Area as one run needs it. Convoy OS (drawer, Trip History) and the Driver app only;
# never in the Client Portal, the Convoy App or tracking links (clients see the pick-up time and the arrival).
# - none: no standby on the trip, a School Bus route run, or a shuttle run not ticked (`trip_runs.standby_needed`). A
#   School Run has standby like other trips (V8-D3), before or after the bus attendant's pick-up (Occurrences::Legs).
#   A two-way trip's way back is its own trip with its own standby.
# - report time = the run's first planned pick-up (a shuttle: that run's first stop; This Date Only shift included) − minutes.
# - at_first_point: set "At the First Pick-up Point" (`same`), or the standby pin is within 20 m of the run's first point.
#   Then there is no separate standby leg: the arrival at Point 1 is the reporting record. Else the Driver app records
#   arrived / left / skipped on the run's standby OccurrenceLegEvent (V8-R1; DriverApp::Drive leg_* / standby_*). The
#   standby is one of the run's legs (Occurrences::Legs).
module Occurrences
  module Standby
    SAME_POINT_METRES = 20

    Info = Data.define(:record, :same, :at_first_point, :minutes, :report_minute, :pickup_minute, :first_point) do
      def report_time = Clock.hm(report_minute)
      def pickup_time = Clock.hm(pickup_minute)
      def separate? = !at_first_point
    end

    module_function

    # points: the run's planned points when already loaded (Stops.planned / .detailed).
    def for(occ, points: nil)
      trip = occ.trip
      s = trip&.standby
      return if s.nil? || occ.school_route_id
      return if occ.trip_run && !occ.trip_run.standby_needed

      first = (points || Stops.planned(occ)).find { it[:use] != "via" && !it[:waypoint] }
      pickup = first&.dig(:planned_minute) || occ.start_time
      Info.new(record: s, same: s.same, at_first_point: s.at_first_point?(first && [ first[:lat], first[:lng] ]), minutes: s.minutes,
               report_minute: pickup - s.minutes, pickup_minute: pickup, first_point: first)
    end

    # Two pins ([lat, lng]) within 20 m: a standby pin this close counts as the first pick-up point.
    def near?(a, b)
      return false unless a&.all?(&:present?) && b&.all?(&:present?)

      Geo.metres(a, b) <= SAME_POINT_METRES
    end
  end
end
