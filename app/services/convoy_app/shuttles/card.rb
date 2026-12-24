# One route on the Shuttles list (V3 H1, HTML shCard): the label band, where it goes (shape, from / to), the direction the card
# shows, the next 3 times at the rider's stop (+ the rest of today, or the next day with runs: "Tomorrow"), the one-line fact
# (running late, every N min, one way, loops, last bus), the next change in 7 days and the old Phase 6 fields (now, usual,
# directions). Everything comes from loaded data: the route (stops, runs), its Days (occurrences from today) and today's
# runs with stop events and live positions. Run inside the company.
#   Card.new(trip:, by:, days:, today_runs:, usual:, pinned:, here:, now:).json
#   Card#distance_m -> metres from `here` to the nearest home-end stop (nil without a location or for a loop)
module ConvoyApp
  module Shuttles
    class Card
      SHOWN = 3

      def initialize(trip:, by:, days:, today_runs:, usual:, pinned:, here:, now:)
        @trip = trip
        @by = by
        @days = days
        @today_runs = today_runs
        @usual = usual
        @pinned = pinned
        @here = here
        @now = now
        @today = Time.zone.today
        @minute = ((now - @today.beginning_of_day) / 60).floor
        @dirs = Shuttles.directions(trip)
        @runs_by_id = trip.runs.index_by(&:id)
      end

      def distance_m
        return @distance_m if defined?(@distance_m)

        @distance_m = @here && Shuttles.home_stops(@trip).filter_map { metres(it) }.min&.round
      end

      def usual? = @usual.trip_id == @trip.id

      def json = @json ||= build

      private

      def build
        dir = direction
        stop = stop_for(dir)
        stops = @trip.stops_in(1)
        {
          id: @trip.id, name: @trip.title, label: @trip.label, route_label: Shuttles.route_label(@trip), route_color: @trip.route_color,
          route_text_color: @trip.route_text_color, by: @by, pinned: @pinned, no_fixed_bus: @trip.no_fixed_bus,
          shape: Shuttles.shape(@trip), from: Shuttles.place(stops.first), to: Shuttles.place(stops.last), stops: stops.map(&:name).uniq,
          site: Shuttles.route_site(@trip), sites: Shuttles.sites(@trip), distance_m:,
          direction: dir, dest: Shuttles.dest(@trip, dir), every_minutes: every(dir), back: back(dir),
          next: next_times(dir, stop), late_minutes: late, next_change: next_change,
          directions: @dirs.map { summary(it) }, now: now_text, usual: usual? ? usual_line : nil
        }
      end

      def metres(stop) = stop.lat && Geo.metres(@here, [ stop.lat, stop.lng ])

      def runs_of(dir) = @trip.runs.select { it.direction == dir }.sort_by(&:start_time)

      # The usual's direction on the usual route; else the direction whose next run today leaves first; else Direction 1.
      def direction
        return @usual.direction if usual? && @dirs.include?(@usual.direction)
        return @dirs.first if @dirs.one?

        @dirs.min_by { |d| times_at(@today, d, 0).find { it >= @minute } || Float::INFINITY } || 1
      end

      # Where the times are read: the usual boarding stop, else the boarding stop nearest the phone, else the first stop.
      def stop_for(dir)
        stops = @trip.stops_in(dir)
        return stops.find { it.id == @usual.stop_id } if @usual.stop_in?(@trip, dir) && stops.any? { it.id == @usual.stop_id }

        boarding = stops.select { it.use_in(dir).in?(%w[pu both]) && it.lat }
        (@here && boarding.min_by { metres(it) }) || stops.first
      end

      # Minutes after midnight the timings of a day reach a stop (index in travel order), cancelled runs left out, one per timing.
      def times_at(date, dir, index)
        @days.runs_on(date).reject(&:cancelled?).select { @runs_by_id[it.trip_run_id]&.direction == dir }.uniq(&:trip_run_id).filter_map { Occurrences::Stops.planned(it)[index]&.dig(:planned_minute) }.sort
      end

      # "Next · Blk 538  07:10 07:30 07:50 +4", else the next day with runs ("Tomorrow · Blk 538").
      def next_times(dir, stop)
        return unless stop

        index = @trip.stops_in(dir).index(stop)
        upcoming = times_at(@today, dir, index).select { it >= @minute }
        date = @today
        if upcoming.empty?
          date = (1..NEXT_CHANGE_DAYS).map { @today + it }.find { times_at(it, dir, index).any? } or return { stop: stop_json(stop, dir), date: nil, day: nil, times: [], more: 0, last: nil }
          upcoming = times_at(date, dir, index)
        end
        { stop: stop_json(stop, dir), date:, day: day_word(date), times: upcoming.first(SHOWN).map { Shuttles.hm(it) },
          more: [ upcoming.size - SHOWN, 0 ].max, last: Shuttles.hm(upcoming.last) }
      end

      def day_word(date) = date == @today ? "today" : date == @today + 1 ? "tomorrow" : "later"

      def stop_json(stop, dir) = { id: stop.id, name: stop.name_in(dir) }

      # Equal gaps between the timings (3 or more) of a direction: "Every 20 min".
      def every(dir)
        starts = runs_of(dir).map(&:start_time)
        gaps = starts.each_cons(2).map { |a, b| b - a }.uniq
        gaps.first if starts.size > 2 && gaps.one? && gaps.first.positive?
      end

      # The other direction of a both-ways route: "back 17:15–19:35".
      def back(dir)
        return unless Shuttles.shape(@trip) == "both"

        starts = runs_of(dir == 1 ? 2 : 1).map(&:start_time)
        starts.any? ? { direction: dir == 1 ? 2 : 1, first: Shuttles.hm(starts.first), last: Shuttles.hm(starts.last) } : nil
      end

      # The most a run on the road now is late (nil when no run is on the road or no live position is known).
      def late
        live = @today_runs.select { !it.cancelled? && Portal::RunState.on_road?(Portal::RunState.call(it, @now)) }
        live.filter_map { Late.of(it, @now) }.max
      end

      def next_change
        found = @days.next_change(@today + 1) or return
        # V8-A4: time_changes + your_run for "Tomorrow: evening buses leave 2 hours earlier" / "your 18:15 bus leaves at 17:30".
        { date: found.date, weekday: found.date.wday, state: found.state, reason: found.reason, resumes_on: found.resumes_on, changes: found.changes,
          shifts: found.shifts.map { { direction: it[:direction], name: DIRECTIONS[it[:direction]], dest: Shuttles.dest(@trip, it[:direction]), minutes: it[:minutes] } },
          time_changes: found.time_changes, your_run: usual? ? found.time_change_of(@usual.run_id) : nil }
      end

      # Phase 6 fields, kept for the current FE.
      def summary(direction)
        runs = runs_of(direction)
        { direction:, name: DIRECTIONS.fetch(direction), dest: Shuttles.dest(@trip, direction), timings: runs.size,
          first: Shuttles.hm(runs.first&.start_time), last: Shuttles.hm(runs.last&.start_time), every_minutes: every(direction) }
      end

      def now_text
        return { state: "none" } if @today_runs.empty?

        live = @today_runs.find { Portal::RunState.on_road?(Portal::RunState.call(it, @now)) }
        return { state: "now", time: live.start_time_hm } if live

        coming = @today_runs.find { !it.cancelled? && Portal::RunState.call(it, @now) == "scheduled" }
        coming ? { state: "next", time: coming.start_time_hm } : { state: "done" }
      end

      def usual_line
        run = @trip.runs.find { it.id == @usual.run_id }
        stop = @trip.stops.find { it.id == @usual.stop_id }
        { time: Shuttles.hm(run&.start_time), stop: stop&.name }
      end
    end
  end
end
