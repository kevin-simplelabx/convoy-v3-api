# V8-E1 Fill with Convoy AI (New Trip, New Booking, Update From a New Route List): one read of pasted text and / or a file
# that is either a trip request or a school bus route list.
#
# Two calls (2026-12-28): Claude refuses one reply that holds both full schemas ("The compiled grammar is too large"). So
# the first call only says the `kind` (a tiny schema), and the second reads it with the existing TripMessage or RouteList
# reader, so both keep their own cleaning and their old kinds. The first call is refused for a route list this company or
# context cannot use, before the second call reads any rows.
#
# Options (columns on the read):
# - prefer: "route_list" (the form is a School Run: a list is tried first, and a trip request read on a School Run stays a
#   School Run) or "trip_request" (any other type, the default).
# - context: "trip" (New Trip, the default) or "booking" (New Booking: a route list is not filled).
# A route list is only read when the company has Route List Import and the context is a trip; otherwise the read fails
# with what to do.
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

      # Reads the file or text in two calls and returns [answer, Ai::Extract::Result] like Base.read.
      def self.read(attachment: nil, text: nil, options: {}, watch: nil)
        reader = new(**options)
        watch&.reader = reader
        first = Ai::Extract.call(instructions: reader.instructions, schema: reader.schema, attachment:, text: reader.input(text),
                                 effort: :low, watch:)
        kind = first.data["kind"]
        reader.check!(kind)

        sub = kind == "route_list" ? RouteList : TripMessage
        data, second = sub.read(attachment:, text:, watch:)
        total = Ai::Extract::Result.new(nil, second.model, first.input_tokens.to_i + second.input_tokens.to_i,
                                        first.output_tokens.to_i + second.output_tokens.to_i)
        [ reader.assemble(kind, data), total ]
      end

      def initialize(prefer: nil, context: nil, **)
        super()
        @prefer = PREFERS.include?(prefer) ? prefer : "trip_request"
        @context = CONTEXTS.include?(context) ? context : "trip"
      end

      def schema = S.object(kind: S.enum(*KINDS, "neither"))

      def instructions
        <<~TEXT
          You get a pasted message and / or a file sent to a private bus company in Singapore. It is one of two things:
          a trip request (someone asking for one or more trips: when, from where to where, how many people or vehicles), or a school bus route list (a list of students with where and when each one is picked up or dropped off, usually from a transport contractor).
          Work out which it is and fill kind: "trip_request", "route_list", or "neither" when it is not one of them.
          When it could be read either way, take it as #{@prefer == 'route_list' ? 'a route list' : 'a trip request'}.
        TEXT
      end

      # The text sent with the file (a line of explanation) or alone (a message or a pasted list).
      def input(text) = text.present? ? "Pasted text:\n#{text.to_s[0, DocumentRead::MAX_TEXT]}" : nil

      # Only the kind comes back in the first call; the second reader reports its own progress.
      def progress(partial)
        return {} unless partial.is_a?(Hash) && KINDS.include?(partial["kind"])

        { kind: partial["kind"] }
      end

      # Refuses a kind this company or context cannot use, before the second call.
      def check!(kind)
        case kind
        when "trip_request" then nil
        when "route_list"
          raise ApplicationService::Error, IN_BOOKING if @context == "booking"
          raise ApplicationService::Error, NOT_ON unless lists?
        else raise ApplicationService::Error, "This does not look like a trip request#{' or a route list' if lists?}"
        end
      end

      # The answer in the shape the form reads: kind plus the trip_request or route_list of the second call.
      def assemble(kind, data)
        return { kind:, route_list: data } if kind == "route_list"

        { kind:, trip_request: school_run_if_preferred(data) }
      end

      private

      def lists? = @context == "trip" && ActsAsTenant.current_tenant&.route_list_import_enabled?

      # A trip request read on a School Run stays a School Run (one way: no return trip).
      def school_run_if_preferred(result)
        return result unless @prefer == "route_list" && @context == "trip"

        result.merge(forms: result[:forms].map do |f|
          next f unless f[:trip][:kind] == "ad_hoc"

          f.merge(trip: f[:trip].merge(kind: "school_run"), return_trip: nil)
        end)
      end
    end
  end
end
