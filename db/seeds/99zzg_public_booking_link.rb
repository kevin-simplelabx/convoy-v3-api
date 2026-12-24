# V8-B2: a public booking to open on the booking link (GET /public/bookings/<code>, /public/view/<view_code>). Tan Wei
# Ming sent it on SimpleDrive's Public Booking Form (mobile ending 8842, the last 4 digits the link asks for); the office
# picked the client Tan Family, confirmed it and put PD6604E on it, so its bus shows (within 24 hours: the trip is about
# 3 hours after the first seed) with a shared tracking link. Codes: `Booking.find_by(po_number: "LINK-8842")`.
# Made once (by PO number); the trip keeps the time of the first seed.
with_company("SD") do
  next if Booking.exists?(po_number: "LINK-8842")

  ops = User.find_by!(email: "ops@simpledrive.sg")
  client = Client.kept.find_by!(name: "Tan Family")
  type_id = PublicBookingForms::Settings.new(PublicBookingForm.sole).vehicle_type_ids.first
  at = Time.current + 3.hours
  at = at.change(min: at.min / 5 * 5)
  trip = { kind: "one_way", start_time: at.strftime("%H:%M"), pax: 10, contact_name: "Tan Wei Ming", contact_phone: "+65 9123 8842",
           points: [ { name: "Bishan MRT Station", lat: 1.3510, lng: 103.8485, use: "pu", note: "Exit A" },
                     { name: "Gardens by the Bay", lat: 1.2816, lng: 103.8636, use: "do" } ],
           vehicles: [ { vehicle_type_id: type_id, count: 1 } ] }
  booking = Bookings::Save.call(booking: Booking.new, actor: nil, source: "public",
                                params: { coordinator_name: "Tan Wei Ming", coordinator_org: "Bishan Hikers Club", coordinator_email: "weiming.tan@gmail.com",
                                          coordinator_phone: "+65 9123 8842", po_number: "LINK-8842", days: [ { date: at.to_date.iso8601, trips: [ trip ] } ] })
  booking.reload.update!(client:)
  Bookings::Approve.call(trip: booking.trips.reload.first, user: ops, trip_value: 1)
  run = TripOccurrence.visible.find_by!(trip: Trip.kept.find_by!(booking_trip_id: booking.trips.first.id))
  Occurrences::Move.call(occurrence: run, vehicle: Vehicle.kept.find_by!(plate: "PD6604E"), scope: "one", user: ops, notice: "dont_send")
  Occurrences::ShareTracking.call(run.reload, ops)
end
