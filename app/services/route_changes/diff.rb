# What the people on the bus need to hear about between two shapes (port of logic/trip-changes.js `diff`): times, stops new /
# moved / taken off / in another order, students new / leaving / changing stop, shuttle runs, days, date, hours, standby, flight,
# notes. Never price or client. Stops are paired by name as the prototype does; every stop moved by the same minutes is one line.
#   Diff.call(before, after) → Result: items [{ kind:, params: }] (words: RouteChangeText), families: the parents whose stop or time
#   changes or whose child is new, riders: { their students' ids => what changed }
module RouteChanges
  class Diff < ApplicationService
    Result = Data.define(:items, :families, :riders) do
      delegate :empty?, :size, to: :items
      # Shuttle riders hear about everything but the driver's own standby and notes.
      def for_riders = items.reject { it[:kind].in?(DRIVER_ONLY) }
    end
    DRIVER_ONLY = %w[standby notes].freeze

    def initialize(before, after)
      @was = before.deep_symbolize_keys
      @now = after.deep_symbolize_keys
      @items = []
      @families = Set.new
      @riders = {}
    end

    def call
      @a = named(@was[:stops])
      @b = named(@now[:stops])
      @pair = Pairs.new(@a, @b)
      dates
      @now[:kind] == "corporate_shuttle" ? shuttle_runs : times
      stops
      students
      details
      Result.new(items: @items, families: @families.size, riders: @riders)
    end

    private

    def add(kind, **params) = @items << { kind:, params: }

    def named(stops)
      stops = stops.to_a
      stops.reject.with_index { |s, i| s[:name].blank? && i.positive? && i < stops.size - 1 }
    end

    def dates
      if !@was[:repeats] && !@now[:repeats]
        add("date", now: @now[:date], was: @was[:date]) if @was[:date] && @now[:date] && @was[:date] != @now[:date]
      elsif @was[:repeats] && @now[:repeats] && @was[:days].sort != @now[:days].sort
        add("days", now: @now[:days], was: @was[:days])
      end
    end

    # Paired stops with a time on both sides: { a:, b: } indexes.
    def times
      timed = @pair.map.select { |i, j| @a[i][:time] && @b[j][:time] }
      moved = timed.select { |i, j| @a[i][:time] != @b[j][:time] }
      whole = moved.size > 2 && moved.size == timed.size && moved.map { |i, j| @b[j][:time] - @a[i][:time] }.uniq.one?
      moved.each do |i, j|
        add("time", stop: (j + 1 unless j.zero?), now: @b[j][:time], was: @a[i][:time], whole:) if !whole || j.zero?
        everyone_at(j)
      end
      add("hours", now: @now[:hours], was: @was[:hours].to_f) if @now[:kind] == "disposal" && @now[:hours].to_f.positive? && @was[:hours].to_f != @now[:hours].to_f
    end

    def stops
      @pair.map.each do |i, j|
        old, new = @a[i], @b[j]
        case @pair.how[i]
        when :order then add("order", name: new[:name], now: j + 1, was: i + 1)
        when :moved
          if new[:name].blank? then add("stop_removed", name: old[:name]) if old[:name].present?
          else
            old[:name].present? ? add("stop_moved", name: new[:name], was: old[:name]) : add("stop_added", name: new[:name], at: nil)
            everyone_at(j)
          end
        end
      end
      @pair.added.each { |j| add("stop_added", name: @b[j][:name], at: @b[j][:time]) if @b[j][:name].present? }
      @pair.gone.each { |i| add("stop_removed", name: @a[i][:name]) if @a[i][:name].present? }
      add("return_stops") if @was[:back_stops] && @now[:back_stops] && lower(@was[:back_stops]) != lower(@now[:back_stops])
    end

    def students
      people = Riders.new(@a, @b)
      people.now.each do |pair|
        r, was = pair.values_at(:rider, :was)
        next if was && @pair.map[was[:at]] == r[:at]

        # Without a name the stop is said by its place.
        where = { stop: @b[r[:at]][:name].presence, place: r[:at] + 1 }
        add(was ? "moves" : "joins", rider: r[:id], name: r[:name], class: r[:class], **where)
        note_rider(r)
      end
      people.left.each { add("leaves", rider: it[:id], name: it[:name], class: it[:class]) }
    end

    def details
      add("standby", now: @now[:standby], was: @was[:standby]) if @was[:standby] != @now[:standby]
      if @now[:kind] == "airport_transfer"
        %i[flight_number flight_time terminal].each do |field|
          was, now = @was.dig(:flight, field), @now.dig(:flight, field)
          add("flight", what: field.to_s, now:, was:) if now.present? && was != now
        end
      end
      add("notes", how: @now[:notes].nil? ? "removed" : @was[:notes] ? "changed" : "added") if @was[:notes] != @now[:notes]
    end

    # Per direction (RunPairs): a run with other stop times, one that moved, then added / taken off.
    def shuttle_runs
      %i[1 2].each do |way|
        pairs = RunPairs.new(*[ @was, @now ].map { |shape| listed(shape, way) })
        direction = way.to_s.to_i if @was[:both_ways] || @now[:both_ways]
        pairs.retimed.each { |was, now| add("run_times", at: start(was), direction:) if was.size == now.size }
        pairs.moved.each { |was, now| add("run", now: start(now), was: start(was), direction:) }
        pairs.added.each { add("run_added", at: start(it), direction:) }
        pairs.removed.each { add("run_removed", at: start(it), direction:) }
      end
    end

    def listed(shape, way) = way == :"2" && !shape[:both_ways] ? [] : shape.dig(:runs, way)
    def start(times) = times.compact.first
    def everyone_at(index) = @b[index][:riders].each { note_rider(it.merge(at: index)) }

    def note_rider(rider)
      @families << rider[:family]
      @riders[rider[:id]] = rider
    end

    def lower(names) = names.map { it.to_s.strip.downcase }
  end
end
