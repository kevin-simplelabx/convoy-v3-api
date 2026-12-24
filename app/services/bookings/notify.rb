# Records a booking event for the bell and, for each coordinator who wants that kind by email, the email it would
# send (recorded; only the customer's cancellations are emailed for real, as E15 by Bookings::Emails). Coordinators:
# active company users who may work on trips (vehicles permission).
module Bookings
  class Notify < ApplicationService
    SUBJECTS = { "new_booking" => "New booking", "client_approved" => "Client approval done", "client_declined" => "Declined by the client",
                 "acknowledged" => "Changes accepted", "cancel_request" => "Cancellation request", "change_reply" => "Changes not accepted",
                 "client_cancelled" => "Cancelled by the client" }.freeze

    def initialize(booking:, kind:, message:, actor_name: nil, trip: nil, at: Time.current)
      @booking = booking
      @kind = kind.to_s
      @message = message
      @actor = actor_name
      @trip = trip
      @at = at
    end

    # Coordinators who want this kind by email (Also by Email): E15 goes to them for the customer's cancellations.
    def self.email_users(kind)
      users = coordinators
      prefs = UserNotificationPreference.where(user: users).index_by(&:user_id)
      users.select { |user| (prefs[user.id] || UserNotificationPreference.new(user:)).then { it.email? && it.wants?(kind.to_s) } }
    end

    def self.coordinators = User.where(company: ActsAsTenant.current_tenant, status: "active").select { |u| u.can?(:vehicles) }

    def call
      event = BookingEvent.create!(booking: @booking, booking_trip: @trip, kind: @kind, message: @message, actor_name: @actor, occurred_at: @at)
      self.class.email_users(@kind).each do |user|
        NotificationEmail.create!(user:, booking_event: event, to: user.email, subject: "#{SUBJECTS[@kind]}: #{@booking.number}",
                                  body: "#{@message}\n\nBooking #{@booking.number} | #{@booking.customer_name}")
      end
      event
    end
  end
end
