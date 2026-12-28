# Booking alerts for the person who booked in the app or the Portal (the client user's linked account, the Individual
# client's account, the account that booked Pay Myself), except the one who did it:
#   confirmed       the company confirmed a trip (Bookings::Approve)
#   changed         the company changed trips (Bookings::Save): Accept Changes or Can't Accept in the app
#   declined        the company declined a trip (Bookings::TripAction reject)
#   cancelled       the company cancelled trips for the customer or confirmed their request (Bookings::Cancel; request: the
#                   cancellation done)
#   cancel_declined the company declined a request (request: the request)
# Tap opens the booking. Inside the booking's company.
module ConvoyApp
  module Alerts
    class Bookings < ApplicationService
      def initialize(booking:, kind:, trip: nil, request: nil, at: Time.current)
        @booking = booking
        @kind = kind.to_s
        @trip = trip
        @request = request
        @at = at
      end

      def call
        ids = Alerts.without_actor(accounts)
        return 0 if ids.empty?

        params, key = details
        Alerts.write(Alerts.rows_for(ids, kind: "booking_#{@kind}", text_key: "booking_#{@kind}", params:, company_id: @booking.company_id, target: "booking",
                                          target_id: @booking.id, dedupe_key: "booking:#{@kind}:#{key}"))
      end

      # The app accounts of the booking: Pay Myself / app booker, the Individual client's person, the linked client user while
      # the link can still open the booking (Bookings.link_live?: a paused or removed link is not told).
      def accounts
        [ @booking.created_by_app_account_id, @booking.client&.app_account_id, linked_account_id ].compact.uniq
      end

      private

      def linked_account_id
        user = @booking.created_by_client_user
        return unless user&.app_account && @booking.client&.kept? && Company.active.exists?(id: @booking.company_id)

        user.app_account_id if ConvoyApp::Bookings.link_live?(user, user.app_account, @at.to_date)
      end

      # [params, key] of the line (NotificationTexts::App).
      def details
        base = { number: @booking.number, company: @booking.company.decorate.display_name }
        case @kind
        when "confirmed" then [ base.merge(date: @trip.date), @trip.id ]
        when "changed" then [ base.merge(title: @booking.title.presence), "#{@booking.id}:#{@at.to_i}" ]
        when "declined" then [ base.merge(date: @trip.date, reason: @trip.rejection_reason.presence), @trip.id ]
        when "cancelled" then [ base.merge(part, fee: (@request.fee if @request.fee.to_d.positive?)), @request.id ]
        else [ base.merge(part, reason: @request.resolution_note), @request.id ]
        end
      end

      # What the cancellation is about: { scope: trip | day | booking, date }.
      def part
        { scope: @request.scope, date: { "trip" => @request.booking_trip, "day" => @request.booking_day }[@request.scope]&.date }
      end
    end
  end
end
