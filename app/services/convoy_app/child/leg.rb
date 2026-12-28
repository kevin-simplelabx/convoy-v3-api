# One leg of the signed-in child: the morning (home stop → school) or afternoon (school → home stop) School Bus on one bus
# day. CCA (asa) plans are never a leg. Status, ETA and lateness come from SchoolLive::Run (as the parent's Live Tracking);
# the bus, the usual bus and the relief driver from SchoolLeg. Built inside the rider's company.
#   Leg.upcoming(ride, now) -> [shown leg, the leg after it] (the first not finished, walking today am, today pm, the next
#   bus day am, pm; design: .notes/domains/convoy-app.md § Child next leg)
module ConvoyApp
  module Child
    class Leg
      ROUTE_INCLUDES = [ :attendant, { plan: :school }, { stops: %i[riders stop_point] }, { vehicle_changes: :vehicle }, { replacements: :vehicle } ].freeze
      SOON = 30

      attr_reader :ride, :session, :date, :route, :stop, :occ, :now

      def self.upcoming(ride, now: Time.current, count: 2)
        legs = []
        day = ride.date
        3.times do
          break if day.nil? || legs.size >= count

          legs.concat(on(ride, day, now).reject(&:finished?))
          day = ride.bus_day_after(day)
        end
        legs.first(count)
      end

      def self.on(ride, day, now) = ride.sessions.filter_map { |s| new(ride, s, day, now:).presence }

      def initialize(ride, session, date, now: Time.current)
        @ride = ride
        @session = session
        @date = date
        @now = now
        place = ride.place(session, date) or return
        @occ = TripOccurrence.where(school_route_id: place[:route].id, date:).where.not(status: LiveMap::NOT_DRIVEN)
                             .includes(*Parents::Live::INCLUDES).first
        @route = @occ&.school_route || SchoolRoute.includes(*ROUTE_INCLUDES).find(place[:route].id)
        @stop = @route.stops.find { it.id == place[:stop].id }
      end

      def presence = route && stop ? self : nil
      def am? = session == "am"
      def today? = date == now.to_date
      def school = ride.school
      def rid = ride.rider.rid

      def run = defined?(@run) ? @run : (@run = occ && today? ? SchoolLive::Run.new(occ, school:, names: {}, absences: {}, now:) : nil)
      def index = route.stops.index(stop)
      def me = run&.stops&.dig(index)

      # Morning: until the bus reaches school; afternoon: until the run ends. The driver's End (or the run completed), else the
      # planned end plus the lateness while the run is on the road (a late bus keeps the leg), else the planned end.
      def finished?
        return false if date > now.to_date
        return true if date < now.to_date
        return now >= at(am? ? route.end_time : last_drop_off) unless occ
        return true if occ.ended_at.present? || occ.completed?

        now >= (run&.running? ? run.end_at : occ.ends_at)
      end

      def not_required? = ride.absence(date)&.covers?(session) || false

      def late_minutes = run&.running? ? run.late_minutes : 0

      def planned_pickup = at(stop.scheduled_time)
      def planned_leave = occ&.starts_at || at(route.start_time)
      def planned_home = at(stop.scheduled_time)

      # The time the status counts down to: the pick-up (morning), the bus leaving school (afternoon).
      def planned_target = am? ? planned_pickup : planned_leave
      def target = planned_target && (planned_target + late_minutes.minutes)
      def minutes = target ? [ ((target - now) / 60.0).ceil, 0 ].max : nil

      def school_arrival = run ? run.end_at : at(route.end_time)
      def home_at = (me && (me[:arrived_at] || run.expected_at(me))) || planned_home

      def on_board?
        return false unless run&.started?
        return true unless am?

        %w[on_board at_school].include?(run.riders.find { it[:rid] == rid }&.dig(:status))
      end

      def at_stop? = am? && me.present? && me[:reached] && !me[:left]

      # Watch Live / the near alert: the morning bus 10 minutes or less from the child's stop (same rule as the parents' map).
      def near? = am? && today? && !not_required? && me.present? && !on_board? && SchoolLeg.near?(run, me, now)

      def status
        late = not_required? ? 0 : late_minutes
        key, text = if not_required? then [ "not_required", "No bus for you #{part}" ]
        elsif !today? then [ "scheduled", scheduled_text ]
        elsif on_board? then [ "on_board", [ "On the bus", am? ? about("at school", school_arrival) : about("home", home_at) ].compact.join(" | ") ]
        elsif minutes.nil? then [ "scheduled", scheduled_text ]
        elsif at_stop? || minutes <= 1 then [ "here", "The bus is almost here!" ]
        elsif minutes <= 10 then [ "near", "The bus is #{minutes} min away. Get ready!" ]
        elsif minutes <= SOON || run&.running? then [ "on_the_way", "Bus on the way | about #{minutes} min" ]
        else [ "scheduled", scheduled_text ]
        end
        text += " | running #{late} min late" if late.positive?
        { key:, text:, minutes: today? && !not_required? ? minutes : nil, late_minutes: late }
      end

      def time_label
        base = am? ? "Pick-up" : "Bus leaves school"
        late_minutes.positive? ? "#{base} | usually #{TimeText.at(planned_target)}" : base
      end

      def where
        return "At #{stop.name}, to #{school.name}" if am?

        [ "From #{school.name}, home to #{stop.name}", (planned_home && "around #{TimeText.at(planned_home)}") ].compact.join(" ")
      end

      def vehicle = @vehicle ||= SchoolLeg.vehicle(occ, route, date)
      def regular = @regular ||= SchoolLeg.regular(route, date)
      def relief = SchoolLeg.relief(occ)
      def original_driver = @original_driver ||= SchoolLeg.original_driver(occ)
      def bus_changed? = SchoolLeg.bus_changed?(vehicle, regular)
      def changed? = bus_changed? || relief.present?

      def change_text = SchoolLeg.change_text(day_word, vehicle:, regular:, relief:, original: original_driver)

      def driver = occ&.driver || occ&.operator_driver

      # Driver always (null name → "Driver to be confirmed"), Bus Attendant only when the route has one. No phone numbers.
      def crew
        d = driver
        list = [ if d then { role: "Driver", name: SchoolLeg.shown_name(d), photo: SchoolLeg.shown_photo(d), covering_today: relief.present? }
                 elsif vehicle&.driver_name.present? then { role: "Driver", name: vehicle.driver_name.split.first, photo: nil, covering_today: false }
                 else { role: "Driver", name: nil, photo: nil, covering_today: false }
                 end ]
        a = route.attendant
        list << { role: "Bus Attendant", name: a.name, photo: a.decorate.photo_info, covering_today: false } if a
        list
      end

      def bus
        v = vehicle or return nil
        { plate: v.plate, description: [ SchoolBus.label(route.bus_size(v)), v.seats && "#{v.seats} seats", [ v.make, v.model ].compact_blank.join(" ") ].compact_blank.join(" | "),
          photo: v.decorate.photo_info }
      end

      # "Today", "Tomorrow", "Mon 7 Dec".
      def day_word
        return "Today" if today?
        return "Tomorrow" if date == now.to_date + 1

        date.strftime("%a %-d %b")
      end

      # "this morning", "tomorrow afternoon", "on Monday morning", "on Mon 14 Dec morning".
      def part
        half = am? ? "morning" : "afternoon"
        return "this #{half}" if today?
        return "tomorrow #{half}" if date == now.to_date + 1

        "on #{date - now.to_date < 7 ? date.strftime('%A') : date.strftime('%a %-d %b')} #{half}"
      end

      def label = am? ? "Morning bus" : "Afternoon bus"

      def hm(time) = time&.strftime("%H:%M")

      private

      # "home about 2:30 PM"; nil while the stop has no time.
      def about(what, time) = time && "#{what} about #{TimeText.at(time)}"

      def at(minutes) = minutes && (date.in_time_zone + minutes.minutes)

      def last_drop_off = route.stops.filter_map(&:scheduled_time).max || route.end_time

      def scheduled_text
        time = planned_target
        what = am? ? "pick-up" : "bus leaves school"
        what += time ? " at #{TimeText.at(time)}" : ", time to be confirmed"
        today? ? what.upcase_first : "#{day_word} | #{what}"
      end
    end
  end
end
