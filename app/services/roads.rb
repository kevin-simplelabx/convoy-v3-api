# Road distances and drive times (V4-C1). Road first (OSRM at ENV OSRM_URL, answers kept 30 days in road_legs); when OSRM
# has no answer for a leg, the straight line at 30 km/h, always marked `straight_line: true`. A point with no pin has no
# distance at all (nil). A failed OSRM is not called again for 2 minutes. Points are [lat, lng].
#   Roads.legs([[a, b], ...])  → [{ km:, min:, straight_line: } or nil]
#   Roads.total(legs)          → { km:, min:, legs:, straight_line_legs: } (nil legs are left out)
#   Roads.matrix(points)       → { km: [[]], min: [[]], straight_line: [[]], straight_line_legs: } (nil rows / columns for no pin)
#   Roads.pairs([[a, b], ...]) → { [a, b] => { km:, min:, straight_line: } } with rounded points: only these legs, from the table service
#   Roads.geometry(points)     → encoded road polyline through the points in order, or nil (OSRM down / no road; never a straight line)
module Roads
  STRAIGHT_KMH = 30.0
  DECIMALS = 5
  BATCH = 45          # /table sources x destinations, as the routing engine does
  MAX_ROUTES = 60     # /route calls one Roads.legs call may make; the rest is straight line now and road once the first ones are cached
  DOWN_FOR = 2 * 60   # seconds
  MAX_LINE_POINTS = 100 # a road line through more points than this is not asked for

  class << self
    attr_writer :client, :down_until

    def client = @client ||= Osrm.new

    def down_until = @down_until ||= 0.0

    def reset! = (@client = nil; @down_until = 0.0)

    def legs(pairs)
      pairs = pairs.map { |a, b| [ round(a), round(b) ] }
      real = pairs.select { |a, b| a && b && a != b }
      known = RoadLeg.lookup(real)
      fetch_routes(real.uniq - known.keys, known)
      pairs.map do |a, b|
        next unless a && b
        next { km: 0.0, min: 0.0, straight_line: false } if a == b

        leg = known[[ a, b ]]
        leg ? road(leg.km.to_f, leg.seconds) : straight(a, b)
      end
    end

    def total(legs)
      legs = legs.compact
      { km: legs.sum { it[:km] }.round(2), min: legs.sum { it[:min] }.round(1), legs: legs.size, straight_line_legs: legs.count { it[:straight_line] } }
    end

    def matrix(points)
      pts = points.map { round(it) }
      n = pts.size
      km, min, sl = Array.new(3) { Array.new(n) { Array.new(n) } }
      idx = pts.each_index.select { pts[it] }
      cells = idx.product(idx).reject { |i, j| i == j || pts[i] == pts[j] }
      known = RoadLeg.lookup(cells.map { |i, j| [ pts[i], pts[j] ] })
      missing = cells.reject { |i, j| known.key?([ pts[i], pts[j] ]) }
      fetch_tables(missing.map { |i, j| [ pts[i], pts[j] ] }, known) if missing.any?
      idx.each do |i|
        idx.each do |j|
          leg = i == j || pts[i] == pts[j] ? { km: 0.0, min: 0.0, straight_line: false } : nil
          if leg.nil?
            row = known[[ pts[i], pts[j] ]]
            leg = row ? road(row.km.to_f, row.seconds) : straight(pts[i], pts[j])
          end
          km[i][j], min[i][j], sl[i][j] = leg[:km], leg[:min], leg[:straight_line]
        end
      end
      { km:, min:, straight_line: sl, straight_line_legs: sl.flatten.count(true) }
    end

    # Many legs that are not every point to every point (Route Fit: a route's own legs + each stop to and from a home).
    def pairs(pairs)
      real = pairs.map { |a, b| [ round(a), round(b) ] }.uniq.select { |a, b| a && b && a != b }
      known = RoadLeg.lookup(real)
      missing = real.reject { known.key?(it) }
      fetch_tables(missing, known) if missing.any?
      real.index_with { |pair| (leg = known[pair]) ? road(leg.km.to_f, leg.seconds) : straight(*pair) }
    end

    def round(p) = p && p[0] && p[1] ? [ p[0].to_f.round(DECIMALS), p[1].to_f.round(DECIMALS) ] : nil

    # Not cached in road_legs: the caller keeps the line (TrackingLink#route_line).
    def geometry(points)
      pts = points.map { round(it) }.compact.chunk_while { |a, b| a == b }.map(&:first)
      return if pts.size < 2 || pts.size > MAX_LINE_POINTS || !usable?

      client.geometry(pts)
    rescue Osrm::Unavailable
      failed!
      nil
    end

    def straight_km(a, b)
      r = ->(x) { x * Math::PI / 180 }
      x = (Math.sin(r.(b[0] - a[0]) / 2)**2) + (Math.cos(r.(a[0])) * Math.cos(r.(b[0])) * (Math.sin(r.(b[1] - a[1]) / 2)**2))
      2 * 6371 * Math.asin(Math.sqrt(x))
    end

    private

    def road(km, seconds) = { km: km.round(2), min: (seconds / 60.0).round(1), straight_line: false }

    def straight(a, b)
      km = straight_km(a, b)
      { km: km.round(2), min: (km / STRAIGHT_KMH * 60).round(1), straight_line: true }
    end

    def usable? = client.configured? && Process.clock_gettime(Process::CLOCK_MONOTONIC) >= down_until

    def failed! = self.down_until = Process.clock_gettime(Process::CLOCK_MONOTONIC) + DOWN_FOR

    # Fills `known` ({ pair => RoadLeg-like }) from /route for pairs not cached; stops at the first failure.
    def fetch_routes(pairs, known)
      rows = []
      pairs.first(MAX_ROUTES).each do |a, b|
        break unless usable?

        hit = client.route(a, b)
        next unless hit # no road between the two (NoRoute): straight line, not cached

        rows << { from: a, to: b, **hit }
      rescue Osrm::Unavailable
        failed!
        break
      end
      keep(rows, known)
    end

    # Fills `known` from /table blocks of at most BATCH x BATCH; only blocks with a missing cell are asked.
    def fetch_tables(pairs, known)
      rows = []
      wanted = pairs.group_by(&:first)
      wanted.keys.each_slice(BATCH) do |sources|
        dests = wanted.values_at(*sources).flatten(1).map(&:last).uniq
        dests.each_slice(BATCH) do |destinations|
          return keep(rows, known) unless usable?

          rows.concat(client.table(sources, destinations))
        rescue Osrm::Unavailable
          failed!
          return keep(rows, known)
        end
      end
      keep(rows, known)
    end

    def keep(rows, known)
      RoadLeg.store(rows)
      rows.each { |r| known[[ r[:from], r[:to] ]] = Struct.new(:km, :seconds).new(r[:km], r[:seconds]) }
    end
  end
end
