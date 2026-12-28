# Watch Live (V2 `v.kidLive`; WIP D3b): the child's own morning bus on a real map, kept as simple as the mock-up. Opens with
# the same rule as the parents' Live Tracking (Leg#near?: from 10 minutes before the bus reaches the child's stop, until
# the child is on board). Only this child's stop, the bus and the line from the bus to the stop: no other stop's place, no
# other children, no other buses. Live updates: TrackChannel screen "child_live" (position while open, run_changed).
#   Live.call(session:, now:) → { state, label, title, text, occurrence_id, eta, stop, look_for, position, path }
#   state: none (no bus in the next 2 weeks) · not_required · closed (not yet / afternoon leg) · near (the map) · on_board
module ConvoyApp
  module Child
    class Live < ApplicationService
      CLOSED = "The live map opens 10 minutes before the bus reaches your stop.".freeze
      GO_NOW = 5

      def initialize(session:, now: Time.current)
        @child = session.dependant
        @now = now
      end

      def call
        Child.with_ride(@child) { |ride, _company| leg_json(Leg.upcoming(ride, now: @now).first) } || leg_json(nil)
      end

      private

      def leg_json(leg)
        return blank("none", "No school bus in the next 2 weeks.") unless leg

        base = { label: "#{leg.label} | Route #{leg.route.label}", title: "Your Bus Is Coming", occurrence_id: leg.occ&.id,
                 stop: { name: leg.stop.name, lat: leg.stop.lat&.to_f, lng: leg.stop.lng&.to_f }, look_for: look_for(leg) }
        state, text = if leg.not_required? then [ "not_required", "No bus for you #{leg.part}." ]
        elsif leg.on_board? then [ "on_board", "You are on the bus." ]
        elsif leg.near? then [ "near", nil ]
        else [ "closed", CLOSED ]
        end
        near = state == "near"
        base.merge(state:, text:, eta: near ? eta(leg) : nil, position: near ? leg.run.position : nil, path: near ? path(leg) : nil)
      end

      def blank(state, text) = { state:, label: nil, title: "Your Bus Is Coming", text:, occurrence_id: nil, eta: nil, stop: nil, look_for: nil, position: nil, path: nil }

      # "3 min until the bus reaches your stop" / "Now | The bus is at your stop", stops before the child's, arrival, Go now.
      def eta(leg)
        me = leg.me
        at = me[:reached] ? (me[:arrived_at] || @now) : leg.run.expected_at(me)
        mins = me[:reached] ? 0 : [ ((at - @now) / 60.0).ceil, 0 ].max
        next_index = leg.run.next_stop&.dig(:index) || leg.index
        before = [ leg.index - next_index, 0 ].max
        here = mins <= 1
        { minutes: mins, minutes_text: here ? "Now" : "#{mins} min", minutes_sub: here ? "The bus is at your stop" : "until the bus reaches your stop",
          stops_before: before, arrives_at: leg.hm(at),
          stops_text: here ? "Get on when the attendant waves you in." : "#{stops_word(before)} | arrives about #{TimeText.at(at)}",
          go_now: mins <= GO_NOW }
      end

      def stops_word(before) = before.zero? ? "Your stop is next" : "#{before} #{before == 1 ? 'stop' : 'stops'} before yours"

      def look_for(leg)
        bus = leg.bus
        { route_label: leg.route.label, plate: bus&.dig(:plate), photo: bus&.dig(:photo) }
      end

      # The line ahead: bus → the child's stop. No other stop is sent.
      def path(leg)
        pos = leg.run.position or return nil
        [ [ pos[:lat].to_f, pos[:lng].to_f ], [ leg.stop.lat&.to_f, leg.stop.lng&.to_f ] ].reject { it.include?(nil) }
      end
    end
  end
end
