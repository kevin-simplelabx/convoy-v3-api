# The road legs of one Plan board day, from one Roads.matrix over the places that matter between trips: each card's first
# pick-up and last drop-off and each bus's parking place. Answers `legs(pairs)` like Roads, so the rules take it as `roads:`;
# a pair outside the matrix is asked from Roads (cache, then OSRM, else a flagged straight line). `pairs` (the legs between a
# trip's own stops, for trip km) are asked from Roads.legs once, up front.
#   book = FleetPlan::RoadBook.new(points, pairs: [[a, b], ...])
#   book.legs([[a, b]]) → [{ km:, min:, straight_line: } or nil]
module FleetPlan
  class RoadBook
    def initialize(points, pairs: [], roads: Roads)
      @roads = roads
      @points = points.compact.map { key(it) }.uniq
      @index = @points.each_with_index.to_h
      @matrix = @points.size > 1 ? roads.matrix(@points) : nil
      wanted = pairs.select { |a, b| a && b }.map { |a, b| [ key(a), key(b) ] }.uniq
      @pairs = wanted.zip(wanted.any? ? roads.legs(wanted) : []).to_h
    end

    def legs(pairs)
      found = pairs.map { |a, b| cell(a, b) }
      missing = pairs.each_index.select { found[it] == :missing }
      if missing.any?
        asked = @roads.legs(missing.map { pairs[it] })
        missing.each_with_index { |i, j| found[i] = asked[j] }
      end
      found
    end

    private

    def key(p) = [ p[0].to_f.round(Roads::DECIMALS), p[1].to_f.round(Roads::DECIMALS) ]

    def cell(a, b)
      return if a.nil? || b.nil?

      pair = [ key(a), key(b) ]
      return @pairs[pair] if @pairs[pair]

      i = @index[pair[0]]
      j = @index[pair[1]]
      return { km: 0.0, min: 0.0, straight_line: false } if i && i == j
      return :missing if i.nil? || j.nil? || @matrix.nil? || @matrix[:km][i][j].nil?

      { km: @matrix[:km][i][j], min: @matrix[:min][i][j], straight_line: @matrix[:straight_line][i][j] }
    end
  end
end
