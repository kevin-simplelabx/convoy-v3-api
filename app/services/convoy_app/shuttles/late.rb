# How late a run on the road is: the live bus's ETA to its next stop (straight line at LiveMap's speed) against that stop's
# planned time, never negative. Shared by the route page (`timing.late_minutes`) and the Shuttles list cards ("Running 8 min
# late"). Needs the occurrence's stop events and its vehicle's live position loaded.
#   Late.next_stop(occ) -> planned stop hash or nil
#   Late.minutes(occ, position, nxt, now) -> Integer or nil
#   Late.of(occ, now) -> Integer or nil (both in one)
module ConvoyApp
  module Shuttles
    module Late
      module_function

      # The first planned stop the bus has not left or skipped.
      def next_stop(occ, planned = Occurrences::Stops.planned(occ))
        events = occ.stop_events.index_by(&:position)
        planned.find { !(events[it[:position]]&.departed_at || events[it[:position]]&.skipped) }
      end

      def minutes(occ, position, nxt, now)
        return unless position && nxt && nxt[:lat] && nxt[:lng]

        planned = LiveMap.at_minute(occ, nxt[:planned_minute]) or return
        eta = now + LiveMap.eta_minutes([ position.lat.to_f, position.lng.to_f ], [ nxt[:lat].to_f, nxt[:lng].to_f ]).minutes
        [ ((eta - planned) / 60).round, 0 ].max
      end

      def of(occ, now) = minutes(occ, occ.vehicle&.live_position, next_stop(occ), now)
    end
  end
end
