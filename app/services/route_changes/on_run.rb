# A route change on one run, for its driver (V9-D1; prototype logic/route-change.js, rcPage / rcStop): the old start and end, the old time and
# place of each point, which points are new, and who joins, changes stop or leaves. A point is named by its `position`, as in
# Occurrences::Stops (the Driver app's points[].position).
#   base: Shape as the driver knew the trip; now: Shape with the change (the run's own trip, or its School Bus route)
#   Old times are the regular ones: a This Date Only move of this run is not part of the change.
module RouteChanges
  class OnRun
    # The changes the parts of the screen do not already show: said in lines.
    MORE = %w[date days hours run_added run_removed return_stops order stop_removed standby flight notes].freeze

    attr_reader :now, :was

    # A point: position (Occurrences::Stops), number (1 = the first point), name, time (minutes), lat, lng, riders.
    def initialize(run, base, now)
      @direction = run.trip_run&.direction || 1
      @run_times = run.trip_run&.stop_minutes
      @base = base.deep_symbolize_keys
      @shape = now.deep_symbolize_keys
      @retimed = run_pairs&.was(@run_times)
      @was = points(@base, @retimed)
      @now = points(@shape, @run_times)
      @pairs = Pairs.new(@was, @now)
      @old = @pairs.map.to_h { |i, j| [ j, i ] }
    end

    def empty? = items.empty?

    # { start_was:, end_was: } "HH:MM", null when it stays.
    def ends
      first = @run_times ? [ @retimed, @run_times ].map { it&.compact&.first } : [ @was, @now ].map { it.first&.dig(:time) }
      { start_was: old_time(*first), end_was: old_time(*end_times) }
    end

    # How many of each, for the one line on the cards.
    def counts
      { joins: joins.size, leaves: leaves.size, moves: moves.size, stops_added: marks.count { |_, m| m[:is_new] }, stops_moved: marks.count { |_, m| m[:was] },
        stops_removed: items.count { it[:kind] == "stop_removed" }, times: marks.count { |_, m| m[:was_at] } }
    end

    # [{ kind, text, was, note }] in the reader's Time Format, for what the counts leave out.
    def more = RouteChangeText.lines(items.select { MORE.include?(it[:kind]) })

    # { position => { was_at:, was: { name, lat, lng }, is_new: } }
    def marks
      @marks ||= @now.each_with_index.to_h do |point, j|
        i = @old[j]
        old = i && @was[i]
        moved = old && @pairs.how[i] == :moved && old[:name].present? && point[:name].present?
        [ point[:position], { was_at: old && old_time(old[:time], point[:time]), was: ({ name: old[:name], lat: old[:lat]&.to_f, lng: old[:lng]&.to_f } if moved),
                              is_new: old.nil? && !new_direction? && point[:name].present? } ]
      end
    end

    # [{ passenger_id, name, level, position }]
    def joins = @joins ||= people.now.filter_map { |p| passenger(p[:rider]) if p[:was].nil? }

    # A student who gets on (off) at another point; not one whose own stop moved. old_position: that point on the route now,
    # null when it is gone.
    def moves
      @moves ||= people.now.filter_map do |p|
        was = p[:was] or next
        next if @pairs.map[was[:at]] == p[:rider][:at]

        passenger(p[:rider]).merge(old_stop_name: @was[was[:at]][:name], old_position: place_of(was[:at]))
      end
    end

    # [{ name, level, stop_name, position }]; why is never said.
    def leaves = @leaves ||= people.left.map { { name: it[:name], level: it[:class], stop_name: @was[it[:at]][:name], position: place_of(it[:at]) } }

    # The points not reached yet that moved, are new or have a new time, the next one first (a run under way):
    # [{ position, number, next, kind: moved | added | time, name, at, was_at, was, metres }].
    def ahead(events)
      done = events.select { it.arrived_at || it.departed_at || (it.skipped && !it.planned_skip) }.map(&:position)
      skipped = events.select(&:planned_skip).map(&:position)
      last = @now.rindex { done.include?(it[:position]) } || -1
      coming = @now.drop(last + 1).reject { skipped.include?(it[:position]) }
      coming.filter_map do |point|
        mark = marks[point[:position]]
        kind = if mark[:was] then "moved" elsif mark[:is_new] then "added" elsif mark[:was_at] then "time" end
        next unless kind

        { position: point[:position], number: point[:number], next: point.equal?(coming.first), kind:, name: point[:name], at: Clock.hm(point[:time]),
          was_at: mark[:was_at], was: mark[:was], metres: metres(mark[:was], point) }
      end
    end

    def items = @items ||= Diff.call(@base, @shape).items

    private

    def people = @people ||= Riders.new(@was, @now)
    def passenger(rider) = { passenger_id: rider[:id], name: rider[:name], level: rider[:class], position: @now[rider[:at]][:position] }
    def place_of(old_index) = @pairs.map[old_index]&.then { @now[it][:position] }

    def old_time(was, now) = (Clock.hm(was) if was && now && was % 1440 != now % 1440)

    # The end is on the shape since V9-D1; on older rows the last stop's time stands in, on both sides.
    def end_times
      return [ @retimed, @run_times ].map { it&.compact&.last } if @run_times
      return [ @was, @now ].map { it.last&.dig(:time) } unless @base[:end] && @shape[:end]

      [ @base[:end], @shape[:end] ]
    end

    # The way back is new: every point would be, and none is news.
    def new_direction? = @was.empty?

    def run_pairs
      return unless @run_times

      way = @direction.to_s.to_sym
      RunPairs.new(@base.dig(:runs, way), @shape.dig(:runs, way))
    end

    # The shape's stops in the order this run drives them; a middle stop without a name is left out (as Diff).
    def points(shape, times)
      stops = in_direction(shape)
      list = stops.each_with_index.map do |s, i|
        { **s, position: position(shape, i, stops.size), number: i + 1, time: @run_times ? times&.at(i) : s[:time] }
      end
      list.reject.with_index { |s, i| s[:name].blank? && i.positive? && i < stops.size - 1 }
    end

    def in_direction(shape)
      return shape[:stops] if @direction == 1
      return [] unless shape[:both_ways]

      shape[:back_stops] ? shape[:back_stops].map { { id: nil, name: it, lat: nil, lng: nil, riders: [] } } : shape[:stops].reverse
    end

    # An afternoon School Bus run starts at the school, which has the last position there (Occurrences::Stops.detailed).
    def position(shape, index, size)
      return index unless shape[:kind] == "school_route" && shape[:stops].first[:id].nil?

      index.zero? ? size - 1 : index - 1
    end

    def metres(was, point)
      return unless was && was[:lat] && point[:lat]

      Geo.metres(was.values_at(:lat, :lng), point.values_at(:lat, :lng)).round(-1)
    end
  end
end
