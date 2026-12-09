# Trips > Bookings > Payment > Add Follow-up (V3 F4): how the client was chased and what happened, and when to follow up
# again. A new follow-up replaces the earlier date. Returns the booking (timeline included).
module Api
  module V1
    class BookingFollowUpsController < BaseController
      # POST /bookings/:booking_id/follow_ups { how: call|email|wa|meet, note, next_on (YYYY-MM-DD, today or later, optional) }
      def create
        booking = policy_scope(Booking).find(params[:booking_id])
        authorize BookingFollowUp.new(booking:)
        follow_up = BookingFollowUps::Create.call(booking:, user: current_user, how: params[:how], note: params[:note], next_on: params[:next_on])
        render json: { data: BookingBlueprint.render_as_hash(BookingsController.load(policy_scope(Booking), booking.id), view: :full),
                       meta: { follow_up_id: follow_up.id } }, status: :created
      end
    end
  end
end
