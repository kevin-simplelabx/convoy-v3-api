# V8-E1 Fill with Convoy AI (New Trip, New Booking, Update From a New Route List): one read of pasted text and / or a file
# that is either a trip request or a school bus route list. One Claude call: the reply says which one it is (`kind`) and
# carries the matching answer in the TripMessage or RouteList shape, so both keep their own cleaning and their old kinds.
#
# Options (columns on the read):
# - prefer: "route_list" (the form is a School Run: a list is tried first, and a trip request read on a School Run stays a
#   School Run) or "trip_request" (any other type, the default).
# - context: "trip" (New Trip, the default) or "booking" (New Booking: a route list is not filled).
# A route list is only read when the company has Route List Import and the context is a trip; otherwise Claude only says
# it is one (route_list null, no paid rows) and the read fails with what to do.
module Ai
  module Readers
    class TripFill < Base
      KINDS = %w[trip_request route_list].freeze
      PREFERS = %w[trip_request route_list].freeze
      CONTEXTS = %w[trip booking].freeze
      IMPORT_OFF = "Route List Import is not turned on for your company. Ask Convoy to turn it on"
      NOT_ON = "This is a school bus route list, and #{IMPORT_OFF}"
      IN_BOOKING = "This is a school bus route list. Open Scheduler, New Trip, and add it there"

      S = Ai::Schema
      NULLABLE = ->(schema) { { anyOf: [ schema, { type: "null" } ] } }

      def initialize(prefer: nil, context: nil, **)
        super()
        @prefer = PREFERS.include?(prefer) ? prefer : "trip_request"
        @context = CONTEXTS.include?(context) ? context : "trip"
      end

      def schema
        S.object(kind: S.enum(*KINDS, "neither"), trip_request: NULLABLE.(TripMessage.schema), route_list: NULLABLE.(RouteList.schema))
      end

      def instructions
        <<~TEXT
          You get a pasted message and / or a file sent to a private bus company in Singapore. It is one of two things:
          a trip request (someone asking for one or more trips: when, from where to where, how many people or vehicles), or a school bus route list (a list of students with where and when each one is picked up or dropped off, usually from a transport contractor).
          Work out which it is and fill every key: kind ("trip_request", "route_list", or "neither" when it is not one of them), trip_request (only when kind is trip_request, else null), route_list (#{list_rule}).
          When it could be read either way, take it as #{@prefer == 'route_list' ? 'a route list' : 'a trip request'}.

          How to read a trip request (the trip_request object):
          #{trip_reader.instructions}

          How to read a route list (the route_list object):
          #{RouteList.fixed_instructions}
        TEXT
      end

      # The text sent with the file (a line of explanation) or alone (a message or a pasted list).
      def input(text) = text.present? ? "Pasted text:\n#{text.to_s[0, DocumentRead::MAX_TEXT]}" : nil

      def progress(partial)
        return {} unless partial.is_a?(Hash) && KINDS.include?(partial["kind"])

        found = partial["kind"] == "route_list" ? RouteList.new.progress(partial["route_list"]) : trip_reader.progress(partial["trip_request"])
        { kind: partial["kind"], **found }
      end

      def clean(r)
        case r[:kind]
        when "route_list" then { kind: "route_list", route_list: route_list(r[:route_list]) }
        when "trip_request" then { kind: "trip_request", trip_request: trip_request(r[:trip_request]) }
        else raise ApplicationService::Error, "This does not look like a trip request#{' or a route list' if lists?}"
        end
      end

      private

      def trip_reader = @trip_reader ||= TripMessage.new

      def lists? = @context == "trip" && ActsAsTenant.current_tenant&.route_list_import_enabled?

      def list_rule
        return "only when kind is route_list, else null" if lists?

        "always null: when it is a route list, set kind to route_list and route_list to null"
      end

      def route_list(data)
        raise ApplicationService::Error, IN_BOOKING if @context == "booking"
        raise ApplicationService::Error, NOT_ON unless lists?
        raise ApplicationService::Error, "This does not look like a route list" if data.blank?

        RouteList.new.clean(data.with_indifferent_access)
      end

      # A trip request read on a School Run stays a School Run (one way: no return trip).
      def trip_request(data)
        raise ApplicationService::Error, "This does not look like a trip request" if data.blank?

        result = trip_reader.clean(data.with_indifferent_access)
        return result unless @prefer == "route_list" && @context == "trip"

        result.merge(forms: result[:forms].map do |f|
          next f unless f[:trip][:kind] == "ad_hoc"

          f.merge(trip: f[:trip].merge(kind: "school_run"), return_trip: nil)
        end)
      end
    end
  end
end
