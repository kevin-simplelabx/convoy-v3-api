# V8-R4 / V8-B4: the booking email log of the public booking on the link (seed 99zzg, PO LINK-8842): E9 received and
# confirmed, then Bus Details (E17) for its run, which is within 24 hours with PD6604E. Rows only (no mail is sent from
# the seed); a fresh seed may already have written them through the services. Safe to run again.
with_company("SD") do
  booking = Booking.find_by(po_number: "LINK-8842") or next
  trip = booking.trips.first
  run = TripOccurrence.visible.joins(:trip).find_by(trips: { booking_trip_id: trip.id })
  base = { company_id: booking.company_id, booking:, recipient_email: booking.coordinator_email, status: "sent" }
  at = booking.created_at

  { "received" => at, "confirmed" => at + 5.minutes }.each do |variant, sent_at|
    next if BookingEmailDelivery.exists?(booking:, kind: "e9", variant:)

    BookingEmailDelivery.create!(base.merge(kind: "e9", variant:, booking_trip: trip, sent_at:, message_id: "seed-e9-#{variant}-#{booking.code}@convoy.sg"))
  end
  if run && !BookingEmailDelivery.bus_details_sent?(run)
    BookingEmailDelivery.create!(base.merge(kind: "e17", booking_trip: trip, occurrence_id: run.id, occurrence_date: run.date, sent_at: at + 10.minutes,
                                            message_id: "seed-e17-#{booking.code}@convoy.sg"))
  end
end
