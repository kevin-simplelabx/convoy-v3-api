# Child Home (V2 `v.kidHome`, values `kd`): the next leg (status strip, time, where, route label, bus, crew, today's change),
# Coming up (a change on the leg after it), After school (in the morning), the help line and the bell's unread count.
# After school carries Ask My Parent (AskParent.card); Watch Live is GET /app/child/live (`watch_live` says whether it is open).
#   Home.call(session:, now:)
module ConvoyApp
  module Child
    class Home < ApplicationService
      def initialize(session:, now: Time.current)
        @session = session
        @child = session.dependant
        @now = now
      end

      def call
        parents = Child.parents(@child)
        legs = Child.with_ride(@child) do |ride, _company|
          shown, after = Leg.upcoming(ride, now: @now)
          shown && { leg: leg_json(shown), coming_up: after && Home.coming_up(after, now: @now), after_school: after_school(shown, after, parents),
                     help: help(shown, parents) }
        end
        { child: Home.child_json(@child), unread: ChildNotification.kept.unread.where(dependant_id: @child.id).count,
          leg: nil, coming_up: nil, after_school: nil, help: help(nil, parents), **legs.to_h }
      end

      def self.child_json(child)
        { id: child.id, name: child.name, first_name: child.first_name, level: child.level, school_name: child.school_name, photo: child.decorate.photo_info }
      end

      # The leg after the shown one, only when its bus or driver changed: { when, kind: bus | driver, title, big, sub, photo }.
      def self.coming_up(leg, now:)
        return if leg.not_required? || !leg.changed?

        whn = leg.part.delete_prefix("on ").upcase_first
        if leg.bus_changed?
          crew = leg.relief ? "route, with a relief driver, #{SchoolLeg.shown_name(leg.relief)}" : "#{leg.route.label} and driver"
          { when: whn, kind: "bus", title: "You will take a different bus", big: leg.vehicle.plate,
            sub: "Instead of #{leg.regular.plate}. Same #{crew}.", photo: leg.vehicle.decorate.photo_info, date: leg.date, session: leg.session }
        else
          was = leg.original_driver ? SchoolLeg.shown_name(leg.original_driver) : "your usual driver"
          same = leg.vehicle ? "Same bus #{leg.vehicle.plate}, same route." : "Same route."
          { when: whn, kind: "driver", title: "A relief driver is driving your bus", big: SchoolLeg.shown_name(leg.relief),
            sub: "Instead of #{was}. #{same}", photo: SchoolLeg.shown_photo(leg.relief),
            date: leg.date, session: leg.session }
        end
      end

      private

      def leg_json(leg)
        st = leg.status
        { session: leg.session, label: leg.label, date: leg.date, day: leg.day_word, occurrence_id: leg.occ&.id, status: st,
          not_required: st[:key] == "not_required" ? { text: "Your parent told the bus you are not riding #{leg.part}. Ask your parent if this is not right." } : nil,
          time: leg.hm(leg.target), time_label: leg.time_label, where: leg.where, stop: { name: leg.stop.name }, school_name: leg.school.name,
          route_label: leg.route.label, bus: leg.bus, crew: leg.crew, change: leg.changed? ? { text: leg.change_text } : nil,
          watch_live: watch_live(leg, st) }
      end

      def watch_live(leg, status)
        return { open: false, text: nil } if status[:key] == "not_required"

        open = leg.near?
        { open:, text: open ? "The bus is close. Watch it coming on the map." : "The live map opens 10 minutes before the bus reaches your stop." }
      end

      # In the morning, the afternoon bus of the same day.
      def after_school(shown, after, parents)
        return unless shown.am? && after && !after.am? && after.date == shown.date

        { title: "After school: bus leaves at #{TimeText.at(after.planned_leave)}", sub: [ (after.planned_home && "Home around #{TimeText.at(after.planned_home)}"), after.vehicle&.plate ].compact.join(" | "),
          not_required: after.not_required?, date: after.date, ask: (AskParent.card(@child, after, parents) if shown.today?) }
      end

      def help(leg, parents)
        who = leg.nil? || leg.route.attendant ? "bus attendant" : "bus driver"
        names = Child.and_list(Child.first_names(parents)).presence || "your parent"
        "Need help? Tell your #{who} or your teacher. They can call #{names}."
      end
    end
  end
end
