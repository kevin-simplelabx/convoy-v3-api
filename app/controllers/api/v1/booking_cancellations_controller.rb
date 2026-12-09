# Trips > Bookings > a booking's Cancellations (V3 F1): the Cancel / Confirm Cancellation dialog (preview), Cancel Booking /
# Cancel Day / Cancel Trip for the client, Confirm Cancellation of a customer's request (Policy Fee, Reduce Fee, Waive Fee
# with an internal reason) or Decline it, and the Accounting Steps of a cancellation.
module Api
  module V1
    class BookingCancellationsController < BaseController
      before_action :set_booking

      # GET /bookings/:booking_id/cancellations/preview?scope=booking|day-<id>|trip-<id> (or request_id=) &fee_kind=&amount=
      def preview
        authorize BookingCancellation, :show?
        request = params[:request_id].present? ? open_request : nil
        now = Time.current
        items = if request
          trips = @booking.trips.index_by(&:id)
          request.items.filter_map { |i| (t = trips[i.booking_trip_id])&.approved? && Bookings::Cancel::Item.new(trip: t, price: i.price, fee: i.policy_fee, text: i.tier_text, confirmed: true) }
        else
          Bookings::Cancel.items(@booking, Bookings::Cancel.choice(@booking, params.require(:scope), now:).trips, at: now, gst:)
        end
        # The dialog shows the fee as typed (no reason needed yet): Waive = 0, Reduce = the amount, at most the policy fee.
        policy_fee = items.select(&:confirmed).sum(0.to_d, &:fee)
        typed = { "waive" => 0.to_d, "reduce" => [ [ params[:amount].to_d, 0 ].max, policy_fee ].min }[params[:fee_kind].to_s]
        quote = Bookings::Cancel.quote(@booking, items, override: typed && { amount: typed.round(2) })
        render json: { data: preview_json(request, items, quote) }
      end

      # POST { scope: booking | day-<id> | trip-<id>, requested_by_name, how: phone | email | whatsapp | in_person, reason,
      #        fee_kind: policy | reduce | waive, amount, internal_reason } — Convoy OS cancels for the client.
      def create
        authorize BookingCancellation
        choice = Bookings::Cancel.choice(@booking, params.require(:scope))
        result = Bookings::Cancel.call(booking: @booking, choice:, actor: current_user, source: "os", mode: "done", reason: params[:reason],
                                       how: params[:how], requested_by_name: params[:requested_by_name], override: override_params)
        render_booking :created, meta: { cancellation_ids: result.all.map(&:id) }
      end

      # POST /bookings/:booking_id/cancellations/:id/confirm { fee_kind, amount, internal_reason }
      def confirm
        authorize BookingCancellation, :update?
        result = Bookings::Cancel.confirm(request: open_request(params[:id]), user: current_user, override: override_params)
        render_booking :ok, meta: { cancellation_ids: result.all.map(&:id) }
      end

      # POST /bookings/:booking_id/cancellations/:id/decline { note }
      def decline
        authorize BookingCancellation, :update?
        Bookings::Cancel.decline(request: open_request(params[:id]), user: current_user, note: params[:note])
        render_booking :ok
      end

      # GET /bookings/:booking_id/cancellations/:id/accounting — what finance enters by hand (Xero stays manual).
      def accounting
        authorize BookingCancellation, :show?
        render json: { data: Bookings::CancellationAccounting.call(@booking.cancellations.is_cancellation.find(params[:id])) }
      end

      # POST /bookings/:booking_id/cancellations/:id/mark_refunded { reference } — the refund was paid back (who, when, ref).
      def mark_refunded = mark("refunded")

      # POST /bookings/:booking_id/cancellations/:id/mark_received { reference } — the fee still due was received.
      def mark_received = mark("received")

      private

      def mark(kind)
        authorize BookingCancellation, :update?
        Bookings::MarkCancellationMoney.call(cancellation: @booking.cancellations.is_cancellation.find(params[:id]), kind:, user: current_user,
                                             reference: params[:reference])
        render_booking :ok
      end

      def set_booking
        @booking = policy_scope(Booking).includes(:client, :client_site, :payments, { cancellation_policy: :tiers, cancellations: :items },
                                                  trips: [ :day, :points ], days: { trips: :points }).find(params[:booking_id])
      end

      def gst = @gst ||= Cancellations::Gst.current
      def open_request(id = params[:request_id]) = @booking.cancellations.is_request.find(id)

      def override_params = params[:fee_kind].presence && { kind: params[:fee_kind], amount: params[:amount], reason: params[:internal_reason] }

      def preview_json(request, items, quote)
        conf = items.any?(&:confirmed)
        {
          title: request ? "Confirm Cancellation" : { "booking" => "Cancel Booking", "day" => "Cancel Day", "trip" => "Cancel Trip" }[params[:scope].to_s.split("-").first],
          request_id: request&.id, policy: Cancellations::Policy.for_booking(@booking).text(gst: gst.on?), gst_on: gst.on?,
          items: items.map do |i|
            { booking_trip_id: i.trip.id, date: i.trip.date, start_time: i.trip.start_time_hm, label: i.trip.kind_name, price: i.price,
              confirmed: i.confirmed, tier: i.confirmed ? i.text : "Not confirmed yet: cancels free", fee: i.fee }
          end,
          free_text: items.any? { !it.confirmed } ? "Trips not confirmed yet cancel at once with no fee." : nil,
          value: quote[:value], policy_fee: quote[:policy_fee], can_lower: quote[:policy_fee].positive?, fee: quote[:fee], paid: quote[:paid],
          billing: quote[:billing]&.billing, refund: quote[:billing]&.refund, due: quote[:billing]&.due,
          billing_text: Bookings::Cancel.billing_text(@booking, conf, quote),
          customer_text: "The customer sees the policy fee #{Cancellations.money(quote[:policy_fee])} and the final fee #{Cancellations.money(quote[:fee])}" \
                         "#{' incl. GST' if gst.on?}. The reason stays internal.",
          action: request ? "Confirm Cancellation" : (conf ? "Cancel for the Client" : "Cancel Now")
        }
      end

      def render_booking(status, meta: nil)
        body = { data: BookingBlueprint.render_as_hash(BookingsController.load(policy_scope(Booking), @booking.id), view: :full) }
        body[:meta] = meta if meta
        render json: body, status:
      end
    end
  end
end
