# Road minutes for the legs a MoveCheck asks about, from one Roads call: each route's own legs, the legs around the
# child's stop when it goes, and every stop to and from the new home (about 3 legs a stop, not every stop to every stop).
module RouteFit
  class Road
    # checks: MoveCheck inputs that share the call (one request, or every request of a session).
    def self.for(*checks)
      new(Roads.pairs(checks.flat_map { pairs(it) }.uniq))
    rescue StandardError => e
      Rails.logger.warn("RouteFit road times failed: #{e.class}: #{e.message}")
      new({})
    end

    def self.pairs(o)
      home = o.dig(:home, :ll)
      am = o[:session] != "PM"
      o[:routes].flat_map do |r|
        stay = r[:stops].reject { (it[:riders] - [ o[:rid] ]).empty? }
        chains = [ r[:stops], stay ].uniq.map { |stops| am ? stops.pluck(:ll) << o[:school] : [ o[:school], *stops.pluck(:ll) ] }
        near = home ? [ o[:school], *r[:stops].pluck(:ll) ].flat_map { [ [ it, home ], [ home, it ] ] } : []
        chains.flat_map { it.each_cons(2).to_a } + near
      end.uniq
    end

    # legs: { [a, b] => { min:, straight_line: } } with rounded points, as Roads.pairs answers.
    def initialize(legs)
      @legs = legs
    end

    # nil = no road answer (the caller uses the straight line and counts it).
    def min(a, b)
      leg = @legs[[ Roads.round(a), Roads.round(b) ]]
      leg[:min] if leg && !leg[:straight_line]
    end
  end
end
