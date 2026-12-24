# V7-E1: SimpleDrive's Public Booking Form, open at convoy.sg/simpledrive/booking with the types priced on the default card.
# Left alone once it exists.
with_company("SD") do
  unless PublicBookingForm.exists?
    PublicBookingForms::Save.call(params: { enabled: true, slug: "simpledrive" }, user: User.find_by!(email: "ops@simpledrive.sg"))
  end
end

# V7-R8c: one request from the form waiting for the office to pick its client (Trips > Bookings > Pending).
with_company("SD") do
  unless Booking.from_public.exists?
    type_id = PublicBookingForms::Settings.new(PublicBookingForm.sole).vehicle_type_ids.first
    points = [ { name: "Changi Airport T3", use: "pu" }, { name: "Raffles Hotel", use: "do" } ]
    trip = { kind: "one_way", start_time: "10:00", pax: 8, points:, vehicles: [ { vehicle_type_id: type_id, count: 1 } ] }
    Bookings::Save.call(booking: Booking.new, actor: nil, source: "public",
                        params: { coordinator_name: "Grace Koh", coordinator_org: "Koh & Partners", coordinator_email: "grace.koh@example.com",
                                  coordinator_phone: "+6591112233", days: [ { date: (Date.current + 14).iso8601, trips: [ trip ] } ] })
  end
end
