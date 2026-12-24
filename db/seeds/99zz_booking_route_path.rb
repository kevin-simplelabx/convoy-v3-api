# V7-F1: waypoints on a booking trip. Google's One-North > Changi Business Park trip (46_bookings) goes along the ECP
# instead of the router's road: the booking form shows the pins, and approving it copies them to the Scheduler trip.
# Safe to run twice (set only while the point has none).
with_company("SD") do
  point = BookingTripPoint.joins(trip: { day: :booking }).where(name: "One-North", leg: "out", bookings: { po_number: "PO-GA-2026-131" }).
          find { it.trip.kind == "one_way" && it.trip.out_points.last&.name == "Changi Business Park" }
  point.update!(vias: [ { lat: 1.2966, lng: 103.8706 }, { lat: 1.3010, lng: 103.9300 } ]) if point && point.path_after.empty?
end
