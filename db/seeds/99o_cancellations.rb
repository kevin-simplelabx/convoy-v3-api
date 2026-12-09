# Cancellations (V3 F1): SimpleDrive's policy (the default, saved: free 48 hours or more before, 50% less than 48 hours
# before, full on the day) and Google Asia Pacific's own (25% less than 48 hours before, 50% on the day); one booking per
# case (PO number CX-…):
#   CX-FREE      Google, not confirmed yet, cancelled in the Client Portal by Linh Tran: free, at once
#   CX-REQUEST   Google, confirmed, tomorrow 20:00: Priya Raman asked in the Client Portal (Cancellation Requested, 25%)
#   CX-POLICY    DBS, confirmed, yesterday 21:00: cancelled the evening before by SimpleDrive for Grace Ong (Phone) at the policy fee (50%),
#                billed after the trip (a line in Client Invoices > Ready to Invoice)
#   CX-REDUCED   Google, two confirmed trips the day before yesterday: Priya asked, SimpleDrive confirmed with the fee halved
#   CX-WAIVED    Marina Bay Sands, on the morning of the trip (full price): cancelled for Kelvin Ng, fee waived
#   CX-PREPAID   Rachel Tan's Personal booking (paid by PayNow), tomorrow 21:00: cancelled for her at 50%, the balance refunded
# PO-GA-2026-131 (46_bookings) loses its policy copy: an older booking that falls back to the client's policy now.
# Idempotent: each booking is made once (by PO number / title).
with_company("SD") do
  ops = User.find_by!(email: "ops@simpledrive.sg")
  Cancellations::Save.call(tiers: [ { when: "hours", hours: 48, fee: "pct", value: 50 }, { when: "day", fee: "pct", value: 100 } ]) unless Cancellations::Policy.company_record

  google = Client.kept.find_by!(name: "Google Asia Pacific")
  unless google.cancellation_policy
    Cancellations::Save.call(client: google, tiers: [ { when: "hours", hours: 48, fee: "pct", value: 25 }, { when: "day", fee: "pct", value: 50 } ])
  end

  types = SeedFiles.vehicle_types(ActsAsTenant.current_tenant).order(:seats).to_a
  v23 = types.find { |t| t.seats == 23 } || types.second || types.first
  today = Date.current
  at = ->(date, hm) { date.in_time_zone + Clock.minutes(hm).minutes }
  pt = ->(name, use, lat, lng) { { name:, use:, lat:, lng: } }
  trip = ->(hm, from, to, pax = 20) { { kind: "one_way", start_time: hm, pax:, distance_km: 14.0, points: [ from, to ], vehicles: [ { vehicle_type_id: v23.id, count: 1 } ] } }
  mbc = pt.("Mapletree Business City", "pu", 1.2747, 103.7990)
  sentosa = pt.("Sentosa Cove", "do", 1.2446, 103.8403)
  mbfc = pt.("Marina Bay Financial Centre Tower 3", "pu", 1.2799, 103.8546)
  expo = pt.("Singapore EXPO Hall 5", "do", 1.3349, 103.9584)

  record = lambda do |client, po_number, coordinator, days, &after|
    next if Booking.exists?(client:, po_number:)

    booking = Bookings::Save.call(booking: Booking.new, actor: ops, params: { client_id: client.id, po_number:, days:, **coordinator })
    after.call(booking.reload)
  end
  approve = ->(booking) { booking.trips.reload.select(&:pending?).each { Bookings::Approve.call(trip: it, user: ops, trip_value: 1) } }
  cancel = lambda do |booking, key, actor:, source:, mode:, now:, **opts|
    booking = Booking.find(booking.id)
    choice = Bookings::Cancel.choice(booking, key, now:)
    Bookings::Cancel.call(booking:, choice:, actor:, source:, mode:, at: now, **opts)
  end
  site = google.sites.find_by!(name: "Mapletree Business City")
  priya = google.users.kept.find_by!(email: "priya.raman@google.com")
  linh = google.users.kept.find_by!(email: "linh.tran@google.com")
  google_coord = { coordinator_name: "Priya Raman", coordinator_org: "Google Asia Pacific", coordinator_email: "priya.raman@google.com",
                   coordinator_phone: "+65 8123 4567", client_site_id: site.id }

  record.(google, "CX-FREE", google_coord.merge(coordinator_name: "Linh Tran", coordinator_email: "linh.tran@google.com"),
          [ { date: today + 8, trips: [ trip.("09:30", mbc, sentosa, 18) ] } ]) do |b|
    cancel.(b, "booking", actor: linh, source: "portal", mode: "request", now: Time.current, reason: "Offsite moved online")
  end

  record.(google, "CX-REQUEST", google_coord, [ { date: today + 1, trips: [ trip.("20:00", mbfc, expo, 28) ] } ]) do |b|
    approve.(b)
    cancel.(b, "booking", actor: priya, source: "portal", mode: "request", now: Time.current, reason: "The roadshow has been moved to next month")
  end

  dbs = Client.kept.find_by!(name: "DBS Bank")
  record.(dbs, "CX-POLICY", { coordinator_name: "Grace Ong", coordinator_org: "DBS Bank", coordinator_email: "grace.ong@dbs.example", coordinator_phone: "+65 9233 4411" },
          [ { date: today - 1, trips: [ trip.("21:00", mbfc, expo, 25) ] } ]) do |b|
    approve.(b)
    cancel.(b, "booking", actor: ops, source: "os", mode: "done", now: at.(today - 2, "21:00"), requested_by_name: "Grace Ong", how: "phone",
                          reason: "Dinner event postponed")
  end

  record.(google, "CX-REDUCED", google_coord.merge(coordinator_name: "Jason Lee", coordinator_email: "jason.lee@google.example"),
          [ { date: today - 2, trips: [ trip.("08:30", mbc, sentosa, 18), trip.("17:30", sentosa, mbc.merge(use: "do"), 18) ] } ]) do |b|
    approve.(b)
    asked = at.(today - 3, "11:20")
    request = cancel.(b, "booking", actor: priya, source: "portal", mode: "request", now: asked, reason: "Team offsite cancelled").request
    half = (request.policy_fee / 2).round(2)
    Bookings::Cancel.confirm(request:, user: ops, at: asked + 3.hours,
                             override: { kind: "reduce", amount: half, reason: "Contract client, first cancellation this year. Agreed half on the phone" })
  end

  mbs = Client.kept.find_by!(name: "Marina Bay Sands")
  record.(mbs, "CX-WAIVED", { coordinator_name: "Kelvin Ng", coordinator_org: "Marina Bay Sands", coordinator_email: "kelvin.ng@mbs.example", coordinator_phone: "+65 9345 6789" },
          [ { date: today - 1, trips: [ trip.("10:00", pt.("Raffles City", "pu", 1.2937, 103.8530), pt.("Jurong Bird Park", "do", 1.3187, 103.7064), 22) ] } ]) do |b|
    approve.(b)
    cancel.(b, "booking", actor: ops, source: "os", mode: "done", now: at.(today - 1, "07:10"), requested_by_name: "Kelvin Ng", how: "phone",
                          reason: "Heavy-rain warning, the outdoor visit is off",
                          override: { kind: "waive", reason: "Weather, agreed with the client to waive" })
  end

  Booking.find_by(po_number: "PO-GA-2026-131")&.cancellation_policy&.destroy
end

# CX-PREPAID: a Personal booking in the Convoy App, paid when sent, confirmed, then cancelled for her by phone.
company = Company.find_by!(code: "SD")
rachel = AppIdentity.find_by!(kind: "mobile", value: "+6591882045").app_account
personal = ConvoyApp::Bookings.account!(rachel, "personal-#{company.id}")
ConvoyApp::Bookings.within(personal) do
  ops = User.find_by!(email: "ops@simpledrive.sg")
  title = "Dinner transfer to Marina Bay"
  unless ConvoyApp::Bookings.visible(personal).exists?(title:)
    car = SeedFiles.vehicle_types(company).order(:seats).first
    booking = ConvoyApp::Bookings::Submit.call(account: personal, params: {
      payer: "self", method: "paynow", agree: true, contact: { me: true },
      booking: { title:, days: [ { date: (Date.current + 1).iso8601, trips: [
        { kind: "one_way", start_time: "21:00", pax: 3, adults: 3, vehicles: [ { vehicle_type_id: car.id, count: 1 } ],
          points: [ { name: "Home", address: "Blk 123 Tampines Street 11, Singapore 521123", lat: 1.3496, lng: 103.9568, use: "pu" },
                    { name: "Marina Bay Sands", lat: 1.2834, lng: 103.8607, use: "do" } ] }
      ] } ] }
    })
    booking.trips.select(&:pending?).each { Bookings::Approve.call(trip: it, user: ops, trip_value: booking.estimate_amount.positive? ? booking.estimate_amount : 60) }
    booking = Booking.find(booking.id)
    Bookings::Cancel.call(booking:, choice: Bookings::Cancel.choice(booking, "booking"), actor: ops, source: "os", mode: "done",
                          requested_by_name: "Rachel Tan", how: "whatsapp", reason: "Dinner moved to next week")
  end
end

puts "Cancellations: company and Google Asia Pacific policies; CX-FREE, CX-REQUEST, CX-POLICY, CX-REDUCED, CX-WAIVED, CX-PREPAID"
