# Which bus fits a school bus request (V9-R4). One engine: RouteFit::MoveCheck answers for every bus of a session; the
# running routes it reads come from RouteFit::Routes. This file has the parts it stands on (port of logic/route-fit.js):
# distance, the time at the kerb, and travel times.
# Travel times (V4-C2): road minutes (Roads, OSRM table) scaled to the route's own pace (its timetable ÷ the road time of
# its legs, 0.8–3, 1.25 when unknown). A leg with no road answer is the straight line at the route's straight-line pace;
# those legs are counted (straight_line_legs).
module RouteFit
  PACE = (0.8..3.0)
  PACE_UNKNOWN = 1.25

  module_function

  def km(a, b)
    return 0 unless a && b

    r = ->(x) { x * Math::PI / 180 }
    dla = r.(b[0] - a[0])
    dlo = r.(b[1] - a[1])
    x = (Math.sin(dla / 2)**2) + (Math.cos(r.(a[0])) * Math.cos(r.(b[0])) * (Math.sin(dlo / 2)**2))
    2 * 6371 * Math.asin(Math.sqrt(x))
  end

  # Minutes a new stop takes at the kerb.
  def dwell(p) = [ 0.5, ((p[:base_dwell] || 30).to_f + (p[:per_student] || 10).to_f) / 60 ].max

  # Travel time function for one route: road minutes × the route's pace, else the straight line at its straight-line pace.
  def timer(r, o, am, dw, st)
    list = am ? r[:stops] + [ { ll: o[:school], tm: r[:end] } ] : [ { ll: o[:school], tm: r[:start] } ] + r[:stops]
    d = t = road = timed = 0.0
    list.each_cons(2) do |a, b|
      next if a[:tm].nil? || b[:tm].nil? || a[:ll].nil? || b[:ll].nil?

      dt = b[:tm] - a[:tm] - dw
      next unless dt.positive?

      d += km(a[:ll], b[:ll])
      t += dt
      m = o[:road]&.min(a[:ll], b[:ll])
      next unless m&.positive?

      road += m
      timed += dt
    end
    v = (t.positive? ? d / t : 0.3).clamp(0.15, 0.9)
    k = road.positive? ? (timed / road).clamp(PACE.begin, PACE.end) : PACE_UNKNOWN
    lambda do |a, b|
      next 0 if a.nil? || b.nil? || a == b

      m = o[:road]&.min(a, b)
      next m * k if m

      st[:legs] << [ a, b ]
      km(a, b) / v
    end
  end
end
