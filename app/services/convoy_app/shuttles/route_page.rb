# Convoy App › Shuttles › a route (the page the list opens): a 14-day strip (no service / changed times / changes), the day's
# banners, the timings of one direction with their state, bus and driver, what changed (another bus, relief driver, cancelled,
# No Fixed Bus), the stops with times, My Stop and the bell, and where the bus is while it runs. Any date from today to today +
# 92 days can be asked (View Schedule picks one); occurrences are real up to the 120-day horizon, there are no virtual runs.
#   RoutePage.call(account:, employer:, trip_id:, date: nil, direction: nil, run_id: nil, now: Time.current)
module ConvoyApp
  module Shuttles
    class RoutePage < ApplicationService
      def initialize(account:, employer:, trip_id:, date: nil, direction: nil, run_id: nil, now: Time.current)
        @account = account
        @employer = employer
        @trip_id = trip_id
        @date = date
        @direction = direction
        @run_id = run_id
        @now = now
      end

      def call
        Shuttles.within(@employer) do
          @today = Time.zone.today
          route = Shuttles.trip!(@employer, @trip_id, @today)
          @date = date_param
          @trip = route.on(@date) # the route as it runs that day (V9-R2)
          dirs = Shuttles.directions(@trip)
          raise ActiveRecord::RecordNotFound if dirs.empty?

          @usual = UsualOf.for(@account, @employer.client)
          @direction = pick_direction(dirs)
          @days = Days.new(route, @today, [ @date, @today + STRIP_DAYS - 1 ].max)
          build
        end
      end

      # Shared with Schedule: the pieces both pages show.
      # V3 H1: the label band (route_label, else the name; route_color + route_text_color), shape, from / to, sites.
      def self.route_json(trip, pinned:, usual:)
        stops = trip.stops_in(1)
        { id: trip.id, name: trip.title, label: trip.label, route_label: Shuttles.route_label(trip), route_color: trip.route_color,
          route_text_color: trip.route_text_color, shape: Shuttles.shape(trip), from: stops.first && Shuttles.place(stops.first),
          to: stops.last && Shuttles.place(stops.last), site: Shuttles.route_site(trip), sites: Shuttles.sites(trip), tags: Shuttles.tags(trip),
          no_fixed_bus: trip.no_fixed_bus, pinned:, directions: Shuttles.direction_list(trip), usual: usual.trip_id == trip.id }
      end

      # H2: the stop picture row and viewer: the stop's photos (the app shows photos[0]), its Street View link and the stop's
      # rider note. V5-F1: `driver_note` is for the Driver app and Convoy OS only, never sent to riders.
      def self.stop_media(stop) = { note: stop.rider_note, photos: stop.photos.map { it.decorate.photo_info }, street_view_url: stop.street_view_url }

      # V8-A4: time_changes (Days) and your_run = the rider's usual timing when it moves or is cancelled that day (the
      # "your 18:15 bus leaves at 17:30" line). Shared with Card and Schedule.
      def self.day_json(day, trip, usual)
        mine = usual.trip_id == trip.id ? day.time_change_of(usual.run_id) : nil
        { state: day.state, reason: day.reason, resumes_on: day.resumes_on,
          shifts: day.shifts.map { { direction: it[:direction], name: DIRECTIONS[it[:direction]], minutes: it[:minutes] } },
          time_changes: day.time_changes, your_run: mine }
      end

      private

      def date_param
        date = @date.present? ? Date.iso8601(@date.to_s) : @today
        raise Error.new("Pick a day from today to #{@today + SCHEDULE_DAYS}", field: :date, code: "out_of_range") unless date.between?(@today, @today + SCHEDULE_DAYS)

        date
      rescue Date::Error
        raise Error.new("Pick a day from today to #{@today + SCHEDULE_DAYS}", field: :date, code: "out_of_range")
      end

      def pick_direction(dirs)
        wanted = @direction.presence&.to_i
        return wanted if wanted && dirs.include?(wanted)
        raise Error.new("This route has no #{Shuttles::DIRECTIONS[wanted].to_s.downcase} direction", field: :direction, code: "not_in_list") if wanted

        @usual.trip_id == @trip.id && dirs.include?(@usual.direction) ? @usual.direction : dirs.first
      end

      def build
        day = @days.day(@date)
        timings = day.state == "no_service" ? [] : Timings.new(@trip, @date, days: @days, now: @now).list(@direction)
        chosen = pick_timing(timings)
        pinned = ShuttlePin.exists?(app_account_id: @account.id, trip_id: @trip.id)
        {
          employer: @employer.json, route: self.class.route_json(@trip, pinned:, usual: @usual),
          today: @today, date: @date, direction: @direction, direction_name: DIRECTIONS.fetch(@direction), direction_dest: Shuttles.dest(@trip, @direction),
          day: day_json(day), strip: @days.strip.map { strip_json(it) }, next_change: next_change,
          usual: usual_json, timings: timings.map { timing_json(it) }, selected_run_id: chosen&.run&.line_id,
          timing: chosen && detail(chosen, timings), stops: chosen ? nil : closed_stops
        }
      end

      # given run, else the one on the road, else the next, else the first (HTML shTmPick).
      def pick_timing(timings)
        timings.find { it.run.line_id == @run_id.to_i } || timings.find { %w[started on_the_way].include?(it.state) } ||
          timings.find { it.state == "scheduled" } || timings.first
      end

      def day_json(day) = self.class.day_json(day, @trip, @usual)


      # run_day false (a weekend or another day the route never runs): no dot on the date dropdown (V3 H1).
      def strip_json(day)
        day_json(day).merge(date: day.date, weekday: day.date.wday, changes: day.changes, run_day: @days.run_day?(day.date))
      end

      def next_change
        found = @days.next_change(@today + 1)
        found && day_json(found).merge(date: found.date, changes: found.changes)
      end

      def usual_json
        return unless @usual.present? && @usual.trip_id == @trip.id

        run = @trip.runs.find { it.line_id == @usual.run_id }
        stop = @trip.stops.find { it.line_id == @usual.stop_id }
        { run_id: @usual.run_id, direction: @usual.direction, time: Shuttles.hm(run&.start_time), stop: stop && { id: stop.line_id, name: stop.name } }
      end

      def timing_json(t)
        first = t.occurrences.first
        usual = @days.usual_start(first)
        # usual_time (V8-R6): the timetable time before a calendar or one-day shift, also on a cancelled run; shift_minutes = time - usual_time.
        { run_id: t.run.line_id, time: first.start_time_hm, usual_time: Clock.hm(usual), shift_minutes: first.start_time - usual, state: t.state,
          state_label: Portal::RunState::LABELS[t.state] || "Cancelled", live: Portal::RunState.on_road?(t.state), past: Portal::RunState.over?(t.state),
          usual: @usual.run?(t.run), change: t.change, buses: t.occurrences.size, occurrence_ids: t.occurrences.map(&:id) }
      end

      def closed_stops
        stops = @trip.stops_in(@direction)
        ActiveRecord::Associations::Preloader.new(records: stops, associations: :photos).call
        stops.map { { stop_id: it.line_id, name: it.name_in(@direction), time: nil, address: it.address, **self.class.stop_media(it) } }
      end

      def detail(timing, timings)
        occs = timing.occurrences
        lead = occs.find { !it.cancelled? } || occs.first
        planned = Occurrences::Stops.planned(lead)
        stops_list = lead.trip.stops_in(@direction)
        events = lead.stop_events.index_by(&:position)
        live = Portal::RunState.on_road?(timing.state)
        nxt = Late.next_stop(lead, planned) if live
        position = live ? lead.vehicle&.live_position : nil
        late = Late.minutes(lead, position, nxt, @now)
        {
          run_id: timing.run.line_id, occurrence_id: lead.id, time: lead.start_time_hm, usual_time: Clock.hm(@days.usual_start(lead)), state: timing.state, state_label: Portal::RunState::LABELS[timing.state] || "Cancelled",
          late_minutes: late, status: status(timing, lead, planned, events, nxt, position, timings),
          buses: buses(timing), stops: stops_json(timing, lead, planned, stops_list, events, nxt),
          line: planned.filter_map { [ it[:lat].to_f, it[:lng].to_f ] if it[:lat] && it[:lng] },
          position: position && { lat: position.lat.to_f, lng: position.lng.to_f, speed_kmh: position.speed_kmh&.round, heading: position.heading, recorded_at: position.recorded_at }
        }
      end

      def status(timing, lead, planned, events, nxt, position, timings)
        first = planned.first
        last = planned.last
        out = { key: timing.state, departs_at: LiveMap.at_minute(lead, first[:planned_minute]) }
        out[:next_stop] = { name: nxt[:name], planned_at: LiveMap.at_minute(lead, nxt[:planned_minute]) } if nxt
        if nxt && position && nxt[:lat] && nxt[:lng]
          out[:next_stop][:eta_at] = @now + LiveMap.eta_minutes([ position.lat.to_f, position.lng.to_f ], [ nxt[:lat].to_f, nxt[:lng].to_f ]).minutes
        end
        out[:arrived] = { stop: last[:name], at: events[last[:position]]&.arrived_at || lead.finished_at } if timing.state == "ended"
        out[:next_bus] = next_bus(timing, timings) if timing.state == "cancelled"
        out
      end

      # The next timing after a cancelled one that still runs: "Next bus 08:40 from <stop>".
      def next_bus(timing, timings)
        after = timings.select { it.run.line_id != timing.run.line_id && !%w[cancelled ended missed].include?(it.state) && it.occurrences.first.start_time > timing.occurrences.first.start_time }
        nxt = after.min_by { it.occurrences.first.start_time } or return
        { run_id: nxt.run.line_id, time: nxt.occurrences.first.start_time_hm, from: @trip.stops_in(@direction).first.name_in(@direction) }
      end

      def buses(timing)
        regulars = Vehicle.where(id: timing.changes.filter_map { it&.dig(:regular_vehicle_id) }).index_by(&:id)
        relief = relief_names(timing.occurrences)
        alerts = alert_lookup(timing)
        timing.occurrences.zip(timing.changes).map { |occ, change| bus_json(occ, change, regulars, relief, alerts) }
      end

      def bus_json(occ, change, regulars, relief, alerts)
        v = occ.vehicle
        info = occ.decorate.customer_driver_info
        { occurrence_id: occ.id, slot_no: occ.slot_no, part: occ.part, plate: v&.plate, description: v && [ v.make, v.model ].compact.join(" ").presence,
          seats: v&.seats, photo: v&.decorate&.photo_info, no_fixed_bus: @trip.no_fixed_bus,
          driver: info && { name: info[:name], photo: info[:photo], relief: change&.dig(:kind) == "driver", regular_name: relief[occ.id] },
          change: change && change_json(change, occ, regulars, alerts) }
      end

      def change_json(change, occ, regulars, alerts)
        case change[:kind]
        when "cancelled" then { kind: "cancelled", at: change[:at], by: @employer.company.name }
        when "driver" then { kind: "driver", set_at: change[:set_at] }
        when "time" then { kind: "time", minutes: change[:minutes], usual_time: change[:usual_time] }
        else
          regular = regulars[change[:regular_vehicle_id]]
          { kind: "bus", set_at: change[:set_at], **alerts[occ.id].to_h,
            usual_bus: regular && { plate: regular.plate, description: [ regular.make, regular.model ].compact.join(" ").presence, seats: regular.seats } }
        end
      end

      # The regular driver's name for a relief driver.
      def relief_names(occs)
        own = Driver.where(id: occs.filter_map(&:original_driver_id)).index_by(&:id)
        operator = OperatorDriver.where(id: occs.filter_map(&:original_operator_driver_id)).index_by(&:id)
        occs.to_h { |o| [ o.id, (own[o.original_driver_id] || operator[o.original_operator_driver_id])&.customer_name ] }
      end

      # For a bus change: where the rider boards, when they are (or were) told, 1 hour before the bus reaches that stop.
      def alert_lookup(timing)
        stop = rider_stop(timing.occurrences.first) or return {}
        keys = timing.occurrences.to_h { [ it.id, Alerts.key("bus", it) ] }
        sent = AppNotification.where(app_account_id: @account.id, dedupe_key: keys.values).pluck(:dedupe_key, :created_at).to_h
        timing.occurrences.to_h do |occ|
          [ occ.id, { alert: { stop: stop[:name], alert_at: LiveMap.at_minute(occ, stop[:minute]) - Alerts::BUS_LEAD, alerted_at: sent[keys[occ.id]] } } ]
        end
      end

      # The stop riders are told about: the usual boarding stop of this route and direction, else the first belled stop, else the
      # first boarding stop.
      def rider_stop(occ)
        planned = Occurrences::Stops.planned(occ)
        stops = occ.trip.stops_in(@direction)
        bells = bells_by_stop
        pick = (stops.index { @usual.stop_in?(@trip, @direction) && it.line_id == @usual.stop_id } ||
                stops.index { bells[it.line_id] == true } || planned.index { it[:use].in?(%w[pu both]) }) or return
        { name: planned[pick][:name], minute: planned[pick][:planned_minute] }
      end

      def bells_by_stop
        @bells ||= ShuttleStopBell.where(app_account_id: @account.id, trip_id: @trip.id, direction: @direction).pluck(:trip_stop_id, :on).to_h
      end

      def stops_json(timing, lead, planned, stops_list, events, nxt)
        bells = bells_by_stop
        mine = @usual.run?(timing.run)
        ended = timing.state == "ended"
        planned.each_with_index.map do |s, i|
          stop = stops_list[i]
          e = events[s[:position]]
          default_bell = @usual.stop_in?(@trip, @direction) && stop.line_id == @usual.stop_id
          { position: s[:position], stop_id: stop.line_id, name: s[:name], address: stop.address, planned_time: s[:planned_time],
            planned_at: LiveMap.at_minute(lead, s[:planned_minute]), boarding: s[:use].in?(%w[pu both]), alighting: s[:use].in?(%w[do both]),
            my_stop: mine && default_bell, bell: bells.fetch(stop.line_id, default_bell), done: ended || !!(e&.departed_at || e&.skipped),
            next: !!(nxt && nxt[:position] == s[:position]), arrived_at: e&.arrived_at, **self.class.stop_media(stop),
            lat: s[:lat]&.to_f, lng: s[:lng]&.to_f }
        end
      end
    end
  end
end
