# Booking and trip status in the Client Portal's words (logic/app-feed.js ST_LBL, bookingStatus): a trip is Sent to
# <transport company> (pending), Changes to Review (awaiting_ack), Awaiting Approval (awaiting_client: the client's own
# approval flow), Confirmed (approved), Declined (rejected), Cancelled, or Cancellation Requested (an open request has
# it, V3 F1). A booking: Cancelled (nothing left but declined / cancelled trips, one cancelled) or Declined, else a
# cancellation request waiting, else any trip with changes to review, else any awaiting approval, else any sent, else
# confirmed.
module Portal
  module BookingStatus
    TRIP = { "pending" => "sent", "awaiting_ack" => "changed", "awaiting_client" => "awaiting_approval", "approved" => "confirmed",
             "rejected" => "declined", "cancelled" => "cancelled" }.freeze
    LABELS = { "sent" => "Sent to Transport", "changed" => "Changes to Review", "awaiting_approval" => "Awaiting Approval",
               "confirmed" => "Confirmed", "declined" => "Declined", "cancelled" => "Cancelled",
               "cancel_requested" => "Cancellation Requested" }.freeze

    # requested: ids of the trips an open cancellation request has (V3 F1): Cancellation Requested until the company answers.
    def self.trip(trip, requested = nil) = requested&.include?(trip.id) && trip.approved? ? "cancel_requested" : TRIP.fetch(trip.status)

    def self.requested_ids(booking) = booking.cancellations.select(&:open?).flat_map { it.items.map(&:booking_trip_id) }

    def self.booking(trips, requested = nil)
      s = trips.map { trip(it, requested) }
      return (s.include?("cancelled") ? "cancelled" : "declined") if (s - %w[declined cancelled]).empty?
      return "cancel_requested" if s.include?("cancel_requested")
      return "changed" if s.include?("changed")
      return "awaiting_approval" if s.include?("awaiting_approval")
      return "sent" if s.include?("sent")

      "confirmed"
    end
  end
end
