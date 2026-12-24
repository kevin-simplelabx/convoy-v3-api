# Booking payments (V3 F2): When They Pay per client (Marina Bay Sands before the trip, DBS Bank after the trip per
# booking, Google Asia Pacific monthly; individuals default to before the trip) and one booking per payment status
# (PO number BP-…; status worked out from the invoices, never stored):
#   BP-NOT-INVOICED   MBS, one trip confirmed, one still pending: Not Invoiced Yet (Issue Invoice)
#   BP-AWAITING       MBS, confirmed in 12 days: invoiced by itself on approval, due in 7 days: Awaiting Payment
#   BP-DUE-NOW        MBS, booked 2 days ahead: due at once: Due Now
#   BP-OVERDUE        MBS, invoiced 9 days ago, due 2 days ago: Overdue
#   BP-PART           MBS, half paid (PayNow): Partly Paid
#   BP-PAID           MBS, paid in full (Bank Transfer): Paid
#   BP-EXTRA          MBS, a second trip confirmed after the first invoice: two invoices (Invoice Extra Trips): Awaiting Payment
#   BP-REFUND-DUE     MBS, paid, cancelled for the client at 50%: Refund Due (Mark Refunded); credit note + fee invoice (V3 F3)
#   BP-REFUNDED       MBS, the same, refund marked paid back: Refunded
#   BP-BALANCE-DUE    MBS, not paid, cancelled at 50%: the fee is left on the invoices (credit note + fee invoice, V3 F3): Due Now
#   BP-PER-BOOKING    DBS, trip done 2 days ago: Billed After Trip (Invoice Booking)
#   BP-PER-BOOKING-INV DBS, invoiced (Invoice Now on its trip): Invoiced
#   BP-MONTH-INV      Google, invoiced (Invoice Now on its trip): Invoiced; Google's other bookings: Billed After Trip
# Convoy App personal: "Dinner transfer to Marina Bay" (99o) Paid; "Airport run, cancelled" Released (refunded in full).
# Idempotent: each booking once (by PO number / title); payments and marks only when the booking is made.
with_company("SD") do
  ops = User.find_by!(email: "ops@simpledrive.sg")
  mbs = Client.kept.find_by!(name: "Marina Bay Sands")
  dbs = Client.kept.find_by!(name: "DBS Bank")
  google = Client.kept.find_by!(name: "Google Asia Pacific")
  # Every client always has a choice now (V8-B6: new clients start monthly / before the trip), so these set the samples.
  mbs.update!(payment_timing: "before")
  dbs.update!(payment_timing: "booking")
  google.update!(payment_timing: "month", pay_day: 15) # Usually pays on the 15th of the following month

  types = SeedFiles.vehicle_types(ActsAsTenant.current_tenant).order(:seats).to_a
  v23 = types.find { |t| t.seats == 23 } || types.second || types.first
  today = Date.current
  pt = ->(name, use, lat, lng) { { name:, use:, lat:, lng: } }
  hotel = pt.("Marina Bay Sands Hotel Tower 1", "pu", 1.2834, 103.8607)
  gardens = pt.("Gardens by the Bay", "do", 1.2816, 103.8636)
  changi = pt.("Changi Airport T3", "do", 1.3554, 103.9864)
  trip = ->(hm, from = hotel, to = gardens, pax = 20) { { kind: "one_way", start_time: hm, pax:, distance_km: 12.0, points: [ from, to ], vehicles: [ { vehicle_type_id: v23.id, count: 1 } ] } }
  coord = { coordinator_name: "Aileen Tan", coordinator_org: "Marina Bay Sands", coordinator_email: "events@mbs.example", coordinator_phone: "+65 6510 2222" }

  record = lambda do |client, po_number, days, people = coord, &after|
    next if Booking.exists?(client:, po_number:)

    booking = Bookings::Save.call(booking: Booking.new, actor: ops, params: { client_id: client.id, po_number:, days:, **people })
    after&.call(Booking.find(booking.id))
  end
  approve = ->(booking, trips = nil) { (trips || booking.trips.reload.select(&:pending?)).each { Bookings::Approve.call(trip: it, user: ops, trip_value: 1) } }
  invoice = ->(booking) { booking.invoices.reload.reverse.find(&:issued?) }
  pay = ->(inv, amount, method) { ClientInvoices::Money.new(invoice: inv, user: ops).pay!(amount: amount.round(2), method:, reference: "Seed #{inv.number}") }
  cancel = lambda do |booking|
    booking = Booking.find(booking.id)
    Bookings::Cancel.call(booking:, choice: Bookings::Cancel.choice(booking, "booking"), actor: ops, source: "os", mode: "done",
                          requested_by_name: "Aileen Tan", how: "phone", reason: "Event called off").done.last
  end

  record.(mbs, "BP-NOT-INVOICED", [ { date: today + 12, trips: [ trip.("18:30"), trip.("22:30", gardens.merge(use: "pu"), hotel.merge(use: "do")) ] } ]) do |b|
    approve.(b, [ b.trips.min_by(&:start_time) ])
  end
  record.(mbs, "BP-AWAITING", [ { date: today + 12, trips: [ trip.("09:00") ] } ]) { approve.(it) }
  record.(mbs, "BP-DUE-NOW", [ { date: today + 2, trips: [ trip.("19:00") ] } ]) { approve.(it) }
  record.(mbs, "BP-OVERDUE", [ { date: today + 10, trips: [ trip.("08:00", hotel, changi) ] } ]) do |b|
    approve.(b)
    invoice.(b).update!(issued_on: today - 9, due_on: today - 2, terms_days: 7)
  end
  record.(mbs, "BP-PART", [ { date: today + 15, trips: [ trip.("10:00"), trip.("16:00", gardens.merge(use: "pu"), hotel.merge(use: "do")) ] } ]) do |b|
    approve.(b)
    pay.(invoice.(b), invoice.(b).total / 2, "PayNow")
  end
  record.(mbs, "BP-PAID", [ { date: today + 20, trips: [ trip.("18:00") ] } ]) do |b|
    approve.(b)
    pay.(invoice.(b), invoice.(b).total, "Bank Transfer")
  end
  record.(mbs, "BP-EXTRA", [ { date: today + 14, trips: [ trip.("09:30"), trip.("21:00", gardens.merge(use: "pu"), hotel.merge(use: "do")) ] } ]) do |b|
    first, second = b.trips.sort_by(&:start_time)
    approve.(b, [ first ])
    Bookings::Invoicing.issue!(booking: b, user: ops)
    approve.(b, [ BookingTrip.find(second.id) ]) # by itself: a separate invoice for the trip confirmed later
  end
  record.(mbs, "BP-REFUND-DUE", [ { date: today + 1, trips: [ trip.("21:00") ] } ]) do |b|
    approve.(b)
    pay.(invoice.(b), invoice.(b).total, "PayNow")
    cancel.(b)
  end
  record.(mbs, "BP-REFUNDED", [ { date: today + 1, trips: [ trip.("21:30") ] } ]) do |b|
    approve.(b)
    pay.(invoice.(b), invoice.(b).total, "PayNow")
    Bookings::MarkCancellationMoney.call(cancellation: cancel.(b), kind: "refunded", user: ops, reference: "DBS FAST 88123")
  end
  record.(mbs, "BP-BALANCE-DUE", [ { date: today + 1, trips: [ trip.("22:00") ] } ]) do |b|
    approve.(b)
    cancel.(b)
  end

  dbs_coord = { coordinator_name: "Grace Ong", coordinator_org: "DBS Bank", coordinator_email: "grace.ong@dbs.example", coordinator_phone: "+65 9233 4411" }
  mbfc = pt.("Marina Bay Financial Centre Tower 3", "pu", 1.2799, 103.8546)
  expo = pt.("Singapore EXPO Hall 5", "do", 1.3349, 103.9584)
  record.(dbs, "BP-PER-BOOKING", [ { date: today - 2, trips: [ trip.("08:30", mbfc, expo, 25) ] } ], dbs_coord) { approve.(it) }
  invoice_now = lambda do |b|
    approve.(b)
    t = Trip.find_by!(booking_trip_id: b.trips.first.id)
    site = b.client_site&.own_billing? ? b.client_site : nil
    ClientInvoices::Edit.new(invoice: ClientInvoices::Draft.call(client: b.client, site:, trip: t, user: ops), user: ops).issue!
  end
  record.(dbs, "BP-PER-BOOKING-INV", [ { date: today + 6, trips: [ trip.("08:30", mbfc, expo, 25) ] } ], dbs_coord, &invoice_now)
  record.(google, "BP-MONTH-INV", [ { date: today + 6, trips: [ trip.("09:00", pt.("Mapletree Business City", "pu", 1.2747, 103.7990), expo, 18) ] } ],
          { coordinator_name: "Priya Raman", coordinator_org: "Google Asia Pacific", coordinator_email: "priya.raman@google.com", coordinator_phone: "+65 8123 4567" },
          &invoice_now)
end

# Convoy App personal: cancelled before it was confirmed, refunded in full: Released.
company = Company.find_by!(code: "SD")
rachel = AppIdentity.find_by!(kind: "mobile", value: "+6591882045").app_account
personal = ConvoyApp::Bookings.account!(rachel, "personal-#{company.id}")
ConvoyApp::Bookings.within(personal) do
  title = "Airport run, cancelled"
  unless ConvoyApp::Bookings.visible(personal).exists?(title:)
    car = SeedFiles.vehicle_types(company).order(:seats).first
    booking = ConvoyApp::Bookings::Submit.call(account: personal, params: {
      payer: "self", method: "card", agree: true, contact: { me: true },
      booking: { title:, days: [ { date: (Date.current + 9).iso8601, trips: [
        { kind: "one_way", start_time: "06:00", pax: 2, adults: 2, vehicles: [ { vehicle_type_id: car.id, count: 1 } ],
          points: [ { name: "Home", address: "Blk 123 Tampines Street 11, Singapore 521123", lat: 1.3496, lng: 103.9568, use: "pu" },
                    { name: "Changi Airport T3", lat: 1.3554, lng: 103.9864, use: "do" } ] }
      ] } ] }
    })
    booking = Booking.find(booking.id)
    Bookings::Cancel.call(booking:, choice: Bookings::Cancel.choice(booking, "booking"), actor: rachel, source: "app", mode: "request", reason: "Trip postponed")
  end
end

puts "Booking payments: When They Pay (MBS before, DBS per booking, Google monthly); BP-* bookings, one per payment status"
