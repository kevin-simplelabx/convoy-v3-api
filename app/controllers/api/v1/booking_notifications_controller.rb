# The bell for bookings: events of the last 14 days the user wants (new bookings from the Portal or the App, client
# approval done or declined, changes accepted or not, cancellation requests, trips the client cancelled before they were
# confirmed), newest first, and how many are unseen. Payment follow-ups due (V3 F4, kind follow_up) come first: one per booking
# whose follow-up date has come and that is not settled; always unseen and counted until a new follow-up or paid.
module Api
  module V1
    class BookingNotificationsController < BaseController
      LABELS = {
        "new_booking" => [ "New booking", "A client sends a booking from the Client Portal or the Convoy App" ],
        "client_approved" => [ "Client approval done", "The client's own approval flow approves a booking and sends it to you" ],
        "client_declined" => [ "Declined by the client", "A booking is declined in the client's approval flow before it reaches you" ],
        "acknowledged" => [ "Changes accepted", "The client accepts the changes you made to a trip" ],
        "cancel_request" => [ "Cancellation request", "The client asks to cancel a booking, a day or a trip" ],
        "change_reply" => [ "Changes not accepted", "The client can't accept the changes you made and says why" ],
        "client_cancelled" => [ "Cancelled by the client", "The client cancels trips you have not confirmed yet (in the Convoy App)" ]
      }.freeze

      before_action :set_preference

      # GET /booking_notifications
      def show
        authorize @pref
        events = BookingEvent.recent.where(kind: @pref.kinds_on)
        unseen = @pref.seen_at ? events.where("occurred_at > ?", @pref.seen_at) : events
        list = events.includes(booking: [ :client, { trips: :day } ]).limit(20).to_a
        Bookings::Assignment.load!(list.map(&:booking).uniq)
        due = follow_ups
        render json: { data: due[:items] + list.map { |e| item(e) },
                       meta: { unseen_count: unseen.count + due[:count], follow_up_count: due[:count], seen_at: @pref.seen_at } }
      end

      # PATCH /booking_notifications/seen — the bell was opened.
      def seen
        authorize @pref
        @pref.update!(seen_at: Time.current)
        render json: { data: { seen_at: @pref.seen_at } }
      end

      # GET /booking_notifications/preferences
      def preferences
        authorize @pref, :show?
        render_preferences
      end

      # PATCH /booking_notifications/preferences { new_booking, client_approved, client_declined, acknowledged, cancel_request,
      #   change_reply, client_cancelled, email }
      def update_preferences
        authorize @pref, :update?
        @pref.update!(params.permit(*BookingEvent::KINDS, :email))
        render_preferences
      end

      private

      def set_preference
        @pref = UserNotificationPreference.for(current_user)
        @pref.company ||= current_user.company || ActsAsTenant.current_tenant
      end

      def item(event)
        b = event.booking
        { id: event.id, kind: event.kind, message: event.message, actor_name: event.actor_name, occurred_at: event.occurred_at,
          unseen: @pref.seen_at.nil? || event.occurred_at > @pref.seen_at, booking_id: b.id, booking_trip_id: event.booking_trip_id,
          booking_number: b.number, client_name: b.customer_name, tab: b.tab }
      end

      # Follow-ups due, most overdue first (company users only: Convoy Admin has no bookings of its own).
      def follow_ups
        return { items: [], count: 0 } if current_user.convoy_admin?

        scope = policy_scope(Booking).follow_up_due
        list = scope.includes(:client, :follow_ups, :cancellations, :payments, { trips: :day }).order(:follow_up_on, :id).limit(20).to_a
        results = BookingPayments::Loader.call(list)
        { items: list.map { follow_up_item(it, results[it.id]) }, count: scope.count }
      end

      def follow_up_item(booking, result)
        last = booking.follow_ups.last
        status = [ result.status.label, result.status.sub.presence ].compact.join(": ")
        { id: "follow_up-#{booking.id}", kind: "follow_up", message: "Follow up: #{booking.number} | #{booking.customer_name}",
          detail: "#{status}#{". Last: #{last.note}" if last}", status: result.status.label, last_note: last&.note, due_on: booking.follow_up_on,
          since: booking.follow_up_on < Date.current, actor_name: nil, occurred_at: nil, unseen: true, booking_id: booking.id, booking_trip_id: nil,
          booking_number: booking.number, client_name: booking.customer_name, tab: booking.tab }
      end

      def render_preferences
        render json: { data: {
          email: @pref.email, user: current_user.name,
          kinds: BookingEvent::KINDS.map { |k| { kind: k, label: LABELS[k][0], description: LABELS[k][1], on: @pref.wants?(k) } }
        } }
      end
    end
  end
end
