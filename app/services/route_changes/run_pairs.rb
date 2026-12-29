# Which old timing of a shuttle is which new one, in one direction (trip-changes.js): the same times = unchanged, the same
# first time = its stop times changed, the same place in the list = moved, the rest was added or taken off.
#   before / after: [[minutes in travel order], ...]
#   retimed, moved: [[old times, new times], ...]; added, removed: [times, ...]
module RouteChanges
  class RunPairs
    attr_reader :retimed, :moved, :added, :removed

    def initialize(before, after)
      @retimed = []
      @moved = []
      a, b = [ before, after ].map { |list| list.to_a.each_with_index.select { |times, _| times.compact.any? } }
      old = a.reject { |times, _| b.any? { it[0] == times } }
      new = b.reject { |times, _| a.any? { it[0] == times } }
      old = take(old, new, @retimed) { |was, now| was[0].compact.first == now[0].compact.first }
      old = take(old, new, @moved) { |was, now| was[1] == now[1] }
      @removed = old.map(&:first)
      @added = new.map(&:first)
    end

    # The old times of a new timing; nil for one that was added.
    def was(times) = (retimed + moved).find { it[1] == times }&.first || (times unless added.include?(times))

    private

    def take(old, new, into)
      old.reject do |was|
        now = new.find { |candidate| yield(was, candidate) } or next
        new.delete(now)
        into << [ was[0], now[0] ]
      end
    end
  end
end
