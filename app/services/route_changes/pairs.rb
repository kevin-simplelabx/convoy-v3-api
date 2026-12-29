# Which old stop is which new one (trip-changes.js `pair`). Same names stay paired in order (longest common order); a name
# elsewhere in the list changed its order; what is left in the same gap is a stop that moved (the same row of the form, the same
# students, or the same number of stops), the rest was added or taken off. "The same row" is ours: the prototype has no stop ids.
#   map { old index => new index }, how { old index => :same | :order | :moved }, gone [old], added [new]
module RouteChanges
  class Pairs
    Gap = Struct.new(:old, :new)

    attr_reader :map, :how

    def initialize(before, after)
      @a = before
      @b = after
      @map = {}
      @how = {}
      @gaps = []
      in_order
      reordered
      moved
      @map = @map.sort.to_h
    end

    def gone = @gaps.flat_map(&:old)
    def added = @gaps.flat_map(&:new)

    private

    def in_order
      longest = lengths
      i = j = 0
      gap = Gap.new([], [])
      while i < @a.size || j < @b.size
        if i < @a.size && j < @b.size && same?(i, j)
          pair(i, j, :same)
          @gaps << gap
          gap = Gap.new([], [])
          i += 1
          j += 1
        elsif j >= @b.size || (i < @a.size && longest[i + 1][j] >= longest[i][j + 1])
          gap.old << i
          i += 1
        else
          gap.new << j
          j += 1
        end
      end
      @gaps << gap
    end

    # Longest common order of names from each place on.
    def lengths
      table = Array.new(@a.size + 1) { Array.new(@b.size + 1, 0) }
      (@a.size - 1).downto(0) do |i|
        (@b.size - 1).downto(0) { |j| table[i][j] = same?(i, j) ? table[i + 1][j + 1] + 1 : [ table[i + 1][j], table[i][j + 1] ].max }
      end
      table
    end

    def reordered
      @gaps.each do |gap|
        gap.old.reject! do |i|
          next if name(@a[i]).empty?

          other = @gaps.find { |g| g.new.any? { same?(i, it) } } or next
          j = other.new.find { same?(i, it) }
          other.new.delete(j)
          pair(i, j, :order)
          true
        end
      end
    end

    def moved
      @gaps.each do |gap|
        gap.old.reject! do |i|
          j = same_stop(gap.new, @a[i]) or next

          gap.new.delete(j)
          pair(i, j, :moved)
          true
        end
        next unless gap.old.size == gap.new.size

        gap.old.zip(gap.new) { |i, j| pair(i, j, :moved) }
        gap.old = []
        gap.new = []
      end
    end

    def same_stop(places, old)
      mine = riders(old)
      places.find { old[:id] && @b[it][:id] == old[:id] } || (mine.any? && places.find { riders(@b[it]).intersect?(mine) }) || nil
    end

    def pair(i, j, how)
      @map[i] = j
      @how[i] = how
    end

    def same?(i, j) = name(@a[i]) == name(@b[j])
    def name(stop) = stop[:name].to_s.strip.downcase
    def riders(stop) = stop[:riders].map { it[:id] }
  end
end
