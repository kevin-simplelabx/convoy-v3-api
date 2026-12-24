# Emails about a booking (sent as "<company> via Convoy", queued once the surrounding transaction commits):
#   E9  update to the person who booked in the Client Portal or the Convoy App: received (it reached the company),
#       confirmed, changed (an edit they must accept), cancelled (the company declined a trip or cancelled its run for its
#       own reasons). One email per action, about the earliest trip it touched.
#   E10 approval to the people the booking's current Client Portal approval step waits for.
#   E14 cancellation update to the person who booked: a request, or trips cancelled (BookingCancellation row).
#   E15 cancellation notice to the company's booking staff who chose Also by Email, when the customer acted.
#   E16 public request copy to the person who sent a Public Booking Form request (V7-E2; no link: they have no account).
# Bookings made in Convoy OS for the client have no booker: no E9 / E14.
module Bookings
  module Emails
    module_function

    # E9. trips: the booking trips the action touched.
    def update(booking, status, trips:, reason: nil)
      to = booker(booking) or return
      trip = Array(trips).min_by { [ it.date, it.start_time ] } or return
      later { BookingMailer.update(booking, trip, status, to[:email], to[:name], reason:).deliver_later }
    end

    # E16 (interim design on the shared layout, V7-E2): a copy of a Public Booking Form request to the person who sent it.
    def public_request(booking)
      return unless booking.from_public? && booking.coordinator_email.present?

      later { BookingMailer.public_request(booking).deliver_later }
    end

    # E10 to whoever the current step waits for (after Submit, or when an approval moves on to the next step).
    def approval(booking)
      later do
        flow = Portal::Approval.for(booking)
        flow.waiting_for.select { it.email.present? }.each { BookingMailer.approval(booking, it).deliver_later }
      end
    end

    # E14 for each cancellation row, and E15 to the company when the customer did it (not when Convoy OS confirms).
    def cancellation(rows, customer:)
      rows.each do |row|
        to = booker(row.booking)
        later { BookingMailer.cancellation_update(row, to[:email], to[:name]).deliver_later } if to
        next unless customer

        kind = row.kind == "request" ? "cancel_request" : "client_cancelled"
        later { Notify.email_users(kind).each { BookingMailer.cancellation_notice(row, it).deliver_later } }
      end
    end

    # The person who made the booking in the Client Portal / Convoy App: { name:, email: } or nil.
    def booker(booking)
      return unless booking.from_portal? || booking.from_app?

      if (u = booking.created_by_client_user)
        { name: u.name, email: u.email } if u.email.present?
      elsif (a = booking.created_by_app_account)
        email = a.identities.find { it.email? && it.personal? } || a.identities.find(&:email?)
        { name: a.display_name, email: email.value } if email
      end
    end

    # Where the person who booked opens the booking: the Convoy App for app bookings, else the Client Portal.
    def booking_url(booking) = WebLinks.url(booking.from_app? ? :app : :portal, "/bookings/#{booking.id}")

    def later(&) = ActiveRecord.after_all_transactions_commit(&)
  end
end
