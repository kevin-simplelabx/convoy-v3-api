# Which drivers will hear about a run from a route change that is still to be sent (V9-R3), so DriverApp::RunNotifications says
# nothing about it: no early and no double message. The change is always sent before its first run starts (TellTimes), so
# nobody is left without word. A bus or driver change is not part of it and is still told at once.
module RouteChanges
  class Waiting
    # changes: RunNotifications' own rows ({ trip_id:, source: { "school_route_id" } }).
    def initialize(trip_ids: [], school_route_ids: [])
      list = trip_ids.any? ? RouteChange.driver_waiting.where(trip_id: trip_ids).includes(:trip).to_a : []
      list += RouteChange.driver_waiting.where(school_route_id: school_route_ids).to_a if school_route_ids.any?
      @changes = list.group_by { key(it.trip_id, it.school_route_id) }
      @members = {}
    end

    def any? = @changes.any?

    def tells?(member, date, trip_id: nil, school_route_id: nil)
      return false if member.empty?

      (@changes[key(trip_id, school_route_id)] || []).any? { |c| c.covers?(date) && members(c).include?(member) }
    end

    private

    def key(trip_id, school_route_id) = trip_id ? [ :trip, trip_id ] : [ :route, school_route_id ]
    def members(change) = @members[change.id] ||= Audience.new(change).drivers.map(&:first)
  end
end
