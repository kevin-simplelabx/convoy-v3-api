# Emails about a booking (sent as "<company> via Convoy", queued once the surrounding transaction commits). Every one is
# logged in booking_email_deliveries (V8-R4, `deliver`):
#   E9  update to the person who booked (Client Portal, Convoy App or the Public Booking Form; V8-B4): received (it
#       reached the company; replaces E16 for the public form), confirmed, changed (an edit they must accept), declined
#       (the company declined a trip, with the reason), cancelled (the company cancelled its run for its own reasons).
#       One email per action, listing the trips it touched, with the Booking ID and the booking links.
#   E10 approval to the people the booking's current Client Portal approval step waits for.
#   E11 bus / driver change to the person who booked, on a run that already had its Bus Details (Bookings::BusEmails).
#   E14 cancellation update to the person who booked: a request, or trips cancelled (BookingCancellation row).
#   E15 cancellation notice to the company's booking staff who chose Also by Email, when the customer acted.
#   E17 Bus Details to the person who booked, once per run (Bookings::BusEmails).
# Bookings made in Convoy OS for a caller have no booker: no E9 / E11 / E14 / E17 (the office copies the booking link).
module Bookings
  module Emails
    module_function

    # E9. trips: the booking trips the action touched. was: { "<trip id>" => "08:30" }, the pick-up time before a change.
    def update(booking, status, trips:, reason: nil, was: {})
      to = booker(booking) or return
      trips = Array(trips)
      return if trips.empty?

      later do
        deliver("e9", booking, to[:email], variant: status, trip: (trips.first if trips.one?)) do
          BookingMailer.with(delivery_id: it).update(booking, trips, status, to[:email], to[:name], reason:, was:)
        end
      end
    end

    # E16 (interim design, V7-E2): no longer sent since V8-B4 (E9 received replaces it). Kept one release; see backlog.md.
    def public_request(booking)
      return unless booking.from_public? && booking.coordinator_email.present?

      later { BookingMailer.public_request(booking).deliver_later }
    end

    # E10 to whoever the current step waits for (after Submit, or when an approval moves on to the next step).
    def approval(booking)
      later do
        flow = Portal::Approval.for(booking)
        flow.waiting_for.select { it.email.present? }.each do |approver|
          deliver("e10", booking, approver.email) { BookingMailer.with(delivery_id: it).approval(booking, approver) }
        end
      end
    end

    # E14 for each cancellation row, and E15 to the company when the customer did it (not when Convoy OS confirms).
    def cancellation(rows, customer:)
      rows.each do |row|
        variant = row.kind == "request" ? "requested" : "cancelled"
        to = booker(row.booking)
        if to
          later do
            deliver("e14", row.booking, to[:email], variant:) { BookingMailer.with(delivery_id: it).cancellation_update(row, to[:email], to[:name]) }
          end
        end
        next unless customer

        kind = row.kind == "request" ? "cancel_request" : "client_cancelled"
        later do
          Notify.email_users(kind).each do |user|
            deliver("e15", row.booking, user.email, variant:) { BookingMailer.with(delivery_id: it).cancellation_notice(row, user) }
          end
        end
      end
    end

    # E17 for one run of a confirmed booking trip; nothing when the run already had it (once per run).
    def bus_details(run, trip)
      to = booker(trip.booking) or return

      deliver("e17", trip.booking, to[:email], trip:, run:) { BookingMailer.with(delivery_id: it).bus_details(run, to[:email], to[:name]) }
    end

    # E11 after Bus Details: fields as ReplacementMailer#bus_change takes them (new / old driver and vehicle, reason).
    def bus_change(run, trip, **fields)
      to = booker(trip.booking) or return

      deliver("e11", trip.booking, to[:email], variant: "bus_change", trip:, run:) do
        ReplacementMailer.with(delivery_id: it).bus_change(run, to[:email], to[:name], **fields)
      end
    end

    # The person who made the booking: { name:, email: } or nil. Client Portal user, Convoy App account (personal email
    # first), or the Public Booking Form's requester (coordinator); none for bookings made in Convoy OS.
    def booker(booking)
      if booking.from_public?
        { name: booking.coordinator_name, email: booking.coordinator_email } if booking.coordinator_email.present?
      elsif !(booking.from_portal? || booking.from_app?) then nil
      elsif (u = booking.created_by_client_user)
        { name: u.name, email: u.email } if u.email.present?
      elsif (a = booking.created_by_app_account)
        email = a.identities.find { it.email? && it.personal? } || a.identities.find(&:email?)
        { name: a.display_name, email: email.value } if email
      end
    end

    # Logs the email (V8-R4) and queues it; the block gets the log row's id and returns the mail. A second E17 for a run
    # hits the unique index and is not sent.
    def deliver(kind, booking, email, variant: nil, trip: nil, run: nil)
      row = BookingEmailDelivery.create!(company_id: booking.company_id, booking:, booking_trip: trip, occurrence_id: run&.id,
                                         occurrence_date: run&.date, kind:, variant:, recipient_email: email)
      yield(row.id).deliver_later
      row
    rescue ActiveRecord::RecordNotUnique
      nil
    end

    def later(&) = ActiveRecord.after_all_transactions_commit(&)
  end
end
