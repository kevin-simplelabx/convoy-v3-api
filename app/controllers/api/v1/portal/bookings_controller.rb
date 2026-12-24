# Client Portal › Bookings: the list (Upcoming, Awaiting Approval, Past), a booking's details, New Booking (its form
# data, the live estimate with the approval it will get, Submit) and Accept Changes on a trip the transport company
# changed, and cancelling (V3 F1: Whole Booking / One Day / One Trip; trips not confirmed yet cancel at once, confirmed
# ones become a request the transport company confirms). Bookings cannot be edited here (not in the design).
module Api
  module V1
    module Portal
      class BookingsController < AppController
        include Pagy::Backend

        TABS = %w[upcoming awaiting past].freeze
        LIST_INCLUDES = [ :client, :created_by, { cancellations: :items, client_site: [], days: { trips: [ :day, :points, :changes_made, :booking ] },
                                                  approval: ::Portal::Approval::INCLUDES } ].freeze
        FULL_INCLUDES = [ *LIST_INCLUDES, :attachments, :payments, { cancellation_policy: :tiers, cancellations: %i[items booking_trip booking_day],
                                                          trips: %i[day points], days: { trips: [ :day, :points, :changes_made, :booking, { vehicles: :vehicle_type } ] } } ].freeze

        # GET /portal/bookings?tab=upcoming|awaiting|past&page= — newest first; meta.counts: the three tabs.
        def index
          authorize_portal Booking
          base = visible
          tab = TABS.include?(params[:tab]) ? params[:tab] : "upcoming"
          pagy, records = pagy(in_tab(base, tab).includes(*LIST_INCLUDES).order(created_at: :desc, id: :desc))
          render json: { data: PortalBookingBlueprint.render_as_hash(records, **view_options(records)),
                         meta: { page: pagy.page, limit: pagy.limit, count: pagy.count, pages: pagy.pages, tab:,
                                 counts: TABS.index_with { in_tab(base, it).count } } }
        end

        def show
          authorize_portal Booking, :show?
          render_booking visible.find(params[:id])
        end

        # GET /portal/bookings/form — what New Booking offers this person.
        def form
          authorize_portal Booking, :create?
          render json: { data: ::Portal::BookingForm.call(client_user: current_client_user) }
        end

        # POST /portal/bookings/estimate { booking: { client_site_id, days: [{ date, trips: [...] }] } } — nothing saved.
        def estimate
          authorize_portal Booking, :create?
          render json: { data: ::Portal::BookingEstimate.call(client_user: current_client_user, params: booking_params) }
        end

        # POST /portal/bookings { booking: {...} } (JSON), or multipart: booking (the same as a JSON string) + files[]
        def create
          authorize_portal Booking, :create?
          booking = ::Portal::SubmitBooking.call(client_user: current_client_user, params: booking_params, files: params[:files])
          render_booking booking, status: :created
        end

        # POST /portal/bookings/:id/approve { note } — the viewer's decision on the step waiting (Approvals, booking detail)
        def approve
          authorize_portal Booking, :show?
          ::Portal::Approval.for(visible.find(params[:id])).approve!(current_client_user, note: params[:note])
          render_booking visible.find(params[:id])
        end

        # POST /portal/bookings/:id/decline { note } (required: "Why is it declined?")
        def decline
          authorize_portal Booking, :show?
          ::Portal::Approval.for(visible.find(params[:id])).decline!(current_client_user, note: params[:note])
          render_booking visible.find(params[:id])
        end

        # GET /portal/bookings/:id/cancel — the cancel dialog: { policy_text, kinds, choices: [{ key, scope, label, rows,
        # total_fee, fee_text, what, action }] } (who may cancel only).
        def cancel_options
          authorize_portal Booking, :cancel?
          booking = visible.includes(*FULL_INCLUDES).find(params[:id])
          render json: { data: ::Portal::BookingCancel.new(booking, current_client_user).dialog }
        end

        # POST /portal/bookings/:id/cancel { scope: booking | day-<id> | trip-<id>, reason } → the booking
        def cancel
          authorize_portal Booking, :cancel?
          booking = visible.find(params[:id])
          raise Pundit::NotAuthorizedError unless current_client_user.may_cancel?(booking)

          choice = Bookings::Cancel.choice(booking, params.require(:scope))
          result = Bookings::Cancel.call(booking:, choice:, actor: current_client_user, source: "portal", mode: "request", reason: params[:reason])
          render json: { data: PortalBookingBlueprint.render_as_hash(visible.includes(*FULL_INCLUDES).find(booking.id), view: :full, **view_options([ booking ])),
                         meta: { cancelled_trip_ids: result.done.flat_map { it.items.map(&:booking_trip_id) }, request_id: result.request&.id } }
        end

        # PATCH /portal/booking_trips/:id/accept_changes
        def accept_changes
          trip = BookingTrip.where(booking: visible).find(params[:id])
          authorize_portal Booking, :accept_changes?
          Bookings::TripAction.call(trip:, action: "acknowledge", actor: current_client_user)
          render_booking trip.booking
        end

        private

        def visible = policy_scope([ :portal, Booking ])

        def in_tab(scope, tab)
          days = BookingDay.where("booking_days.booking_id = bookings.id AND booking_days.date >= ?", Date.current).select(1)
          case tab
          when "upcoming" then scope.where("EXISTS (#{days.to_sql})")
          when "past" then scope.where("NOT EXISTS (#{days.to_sql})")
          else scope.where(id: BookingTrip.where(status: "awaiting_client").select(:booking_id))
          end
        end

        def view_options(records)
          { viewer: current_client_user, buses: ::Portal::BookingBuses.call(Array(records).flat_map { it.days.flat_map(&:trips) }) }
        end

        # The booking fields New Booking sends (no client: the signed-in organisation; no standby: the transport company adds it).
        def booking_params
          raw = params.require(:booking)
          raw = ActionController::Parameters.new(JSON.parse(raw)) if raw.is_a?(String)
          reject_nested_luggage(raw)
          raw.permit(*(Bookings::Save::PERMIT - [ :client_id ]))
        rescue JSON::ParserError
          raise ActionController::BadRequest, "booking is not valid JSON"
        end

        # Luggage is flat (luggage_cabin ... luggage_oversized) in both directions, as in Convoy OS; a nested object would be dropped silently.
        def reject_nested_luggage(raw)
          trips = Array.wrap(raw[:days]).flat_map { Array.wrap(it[:trips]) }
          return unless trips.any? { it.respond_to?(:key?) && it.key?(:luggage) }

          raise ApplicationService::Error.new("Send luggage as luggage_cabin, luggage_medium, luggage_large, luggage_extra_large and luggage_oversized on each trip, not as a luggage object",
                                              code: "luggage_flat", field: :trips)
        end

        def render_booking(booking, status: :ok)
          booking = visible.includes(*FULL_INCLUDES).find(booking.id)
          render json: { data: PortalBookingBlueprint.render_as_hash(booking, view: :full, **view_options([ booking ])) }, status:
        end
      end
    end
  end
end
