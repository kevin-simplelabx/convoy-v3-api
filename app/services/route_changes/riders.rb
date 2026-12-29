# The students of two stop lists, paired: by id, else by name (a list imported again gives new ids).
#   now  [{ rider:, was: }] every student now, with who they were (nil = new); a rider carries at: the index of its stop
#   left [rider] those no longer on the list
module RouteChanges
  class Riders
    attr_reader :now, :left

    def initialize(before, after)
      old = on(before)
      new = on(after)
      @left = old.reject { |r| new.any? { it[:id] == r[:id] } }
      @now = new.map { |r| { rider: r, was: old.find { it[:id] == r[:id] } || same_name(r) } }
    end

    private

    def on(stops) = stops.each_with_index.flat_map { |s, at| s[:riders].map { it.merge(at:) } }

    def same_name(rider)
      @left.find { it[:name].to_s.strip.casecmp?(rider[:name].to_s.strip) }&.tap { @left.delete(it) }
    end
  end
end
