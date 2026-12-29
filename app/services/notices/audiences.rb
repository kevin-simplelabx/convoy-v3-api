# Who a notice can go to, by what it is for (V5-B3, prototype `ntTos` in logic/mixins/notices.js; decisions Q7):
#   School Routes          parents (Convoy App), kids = Students (child accounts), school = School Staff (later)
#   Corporate Shuttle      riders (staff riders, Convoy App), client = Client Users (later)
#   School Run             parents = Parents on the Name List (recorded), client = Main Contractor (recorded)
#   every other trip kind  contact = Trip Contact (recorded), riders = Passengers who booked in the app, client (later)
# A Dry Run trip gets no notice. `delivery`: app (the Convoy App sends it), recorded (stored only: SMS / WhatsApp later),
# later (not available yet: refused). The default is the first audience that can be picked.
module Notices
  class Audiences
    Option = Data.define(:key, :label, :description, :delivery) do
      def available? = delivery != "later"
      def to_h = { key:, label:, description:, delivery:, available: available? }
    end

    LATER_CLIENT = [ "client", "Client Users", "The client's users in the Client Portal, coming later", "later" ].freeze
    GROUPS = {
      "school_routes" => [
        [ "parents", "Parents", "Parents of riders on the routes, in the Convoy App", "app" ],
        [ "kids", "Students", "Students with a child account in the Convoy App", "app" ],
        [ "school", "School Staff", "The school's users in the Client Portal, coming later", "later" ]
      ],
      "shuttle" => [ [ "riders", "Riders", "Staff who ride this shuttle, in the Convoy App", "app" ], LATER_CLIENT ],
      "school_run" => [
        [ "parents", "Parents on the Name List", "By SMS or WhatsApp to the phone numbers on the name list (no app for School Runs)", "recorded" ],
        [ "client", "Main Contractor", "The main contractor's contact, by SMS or WhatsApp", "recorded" ]
      ],
      "trip" => [
        [ "contact", "Trip Contact", "The contact person on the trip, by SMS or WhatsApp", "recorded" ],
        [ "riders", "Passengers", "Passengers who booked in the Convoy App", "app" ],
        LATER_CLIENT
      ]
    }.transform_values { |rows| rows.map { Option.new(*it) } }.freeze

    attr_reader :group

    # notice: a Notice (its trip / school); or trip: / school: for the picker.
    # The trip as it runs on the notice's first day (V9-R2: the parents are those on that day's name list).
    def self.for(notice)
      trip = notice.trip
      trip = trip.on((notice.starts_at || Time.current).to_date) if trip&.persisted?
      new(notice.for_school? ? "school_routes" : group_of(trip), trip:)
    end

    def self.group_of(trip)
      return if trip.nil?
      return "dry_run" if trip.dry_run?
      return "shuttle" if trip.corporate_shuttle? # a trip with a timetable
      return "school_run" if trip.school_run?

      "trip"
    end

    def initialize(group, trip: nil)
      @group = group
      @trip = trip
    end

    def options = GROUPS.fetch(@group, [])
    def option(key) = options.find { it.key == key.to_s }
    def default = options.find(&:available?)&.then { [ it.key ] } || []

    def hint
      case @group
      when "school_routes" then "School Bus routes: parents and students in the Convoy App"
      when nil then "Pick a trip first. Who a notice can go to depends on the trip type."
      when "dry_run" then "A Dry Run trip can't have a notice"
      else "Who it can go to depends on the trip type (#{@trip.kind_name})"
      end
    end

    # Refuses what this notice can't go to (422): a Dry Run trip, a key not offered for its kind, one not available yet.
    def check!(keys)
      raise ApplicationService::Error.new("A Dry Run trip can't have a notice", code: "dry_run") if @group == "dry_run"

      keys.each do |key|
        opt = option(key)
        unless opt
          raise ApplicationService::Error.new("#{Notice.human_audience(key)} can't get a notice for #{subject}", code: "audience_not_allowed",
                                              details: { audience: key, allowed: options.select(&:available?).map(&:key) })
        end
        raise ApplicationService::Error.new("#{opt.label} is not available yet", code: "not_available_yet", details: { audience: key }) unless opt.available?
      end
    end

    def delivered?(key) = option(key)&.delivery == "app"

    # Phone numbers a recorded audience would get (SMS / WhatsApp come later): counted on the send row.
    def phones(key)
      return [] unless @trip

      list = case [ @group, key.to_s ]
      when %w[trip contact] then [ @trip.requestor_phone, (@trip.guest_phone unless @trip.guest_is_requestor?) ]
      when %w[school_run client] then [ @trip.contractor_contact_phone ]
      when %w[school_run parents] then TripStopStudent.where(trip_stop_id: @trip.stops.select(:id)).pluck(:phone, :phone2).flatten
      else []
      end
      list.compact_blank.map { it.gsub(/\s/, "") }.uniq
    end

    def to_h = { group: @group, hint:, options: options.map(&:to_h), default: }

    private

    def subject = @group == "school_routes" ? "School Bus routes" : "a #{@trip.kind_name}"
  end
end
