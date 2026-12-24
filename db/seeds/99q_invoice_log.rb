# How You Invoice + Invoice Log (V3 F3).
# SimpleDrive stays on Convoy Invoices: its prepaid / invoiced cancellations in 99p (BP-REFUND-DUE, BP-REFUNDED,
# BP-BALANCE-DUE) come with the credit note for the full value and the cancellation fee invoice paid from it ("Credit note").
# Island Coaches (ICS) invoices in its own software (Manual): Admin finance@islandcoaches.sg / Island123!; client Mapletree
# Investments pays before the trip (PO number IC-…):
#   IC-LOG-OPEN    confirmed: its invoice waits in the Invoice Log (New Invoice, To Do)
#   IC-LOG-DONE    invoice made in their software as XERO-INV-1001 (Done), half paid: Partly Paid
#   IC-LOG-CANCEL  paid (XERO-INV-1002), cancelled for the client at 50%: Credit Note + Cancellation Fee Invoice + Refund (To Do)
# plus a goodwill credit note on IC-LOG-DONE ticked off as XERO-CN-0007 (Done).
# Idempotent: each booking once (by PO number); payments and ticks only when the booking is made.
ics = Company.find_by!(code: "ICS")
with_company("ICS") do
  admin = User.find_or_initialize_by(email: "finance@islandcoaches.sg").tap do |u|
    u.assign_attributes(name: "Island Coaches Finance", role: :admin, owner: true, company: ics)
    u.password = "Island123!" if u.new_record?
    u.save!
  end
  settings = FinanceSetting.current
  settings.update!(invoicing_mode: "manual", gst_on: true, gst_rate: 9, gst_mode: "excl", brand_name: "Island Coaches Pte Ltd") unless settings.invoicing_manual?
  types = SeedFiles.vehicle_types(ics).order(:seats).to_a
  coach = types.find { |t| t.seats >= 40 } || types.last
  RateCard.find_by(name: "Standard Rates") || RateCards::Save.call(card: RateCard.new, params: RateCards::Standard.params(name: "Standard Rates", types: [ coach ]))
  client = Client.kept.managed.find_or_create_by!(name: "Mapletree Investments") do |c|
    c.assign_attributes(uen: "200205151R", payment_timing: "before", billing_address: "10 Pasir Panjang Road, #13-01, Singapore 117438",
                        contact_name: "Jasmine Koh", phone: "+65 6377 6111", email: "events@mapletree.example")
  end

  today = Date.current
  pt = ->(name, use, lat, lng) { { name:, use:, lat:, lng: } }
  mbc = pt.("Mapletree Business City", "pu", 1.2747, 103.7990)
  sentosa = pt.("Resorts World Sentosa", "do", 1.2540, 103.8238)
  coord = { coordinator_name: "Jasmine Koh", coordinator_org: "Mapletree Investments", coordinator_email: "events@mapletree.example", coordinator_phone: "+65 6377 6111" }
  record = lambda do |po_number, date, hm, &after|
    next if Booking.exists?(client:, po_number:)

    days = [ { date:, trips: [ { kind: "one_way", start_time: hm, pax: 40, distance_km: 15.0, points: [ mbc, sentosa ], vehicles: [ { vehicle_type_id: coach.id, count: 1 } ] } ] } ]
    booking = Bookings::Save.call(booking: Booking.new, actor: admin, params: { client_id: client.id, po_number:, days:, **coord })
    booking.trips.reload.each { Bookings::Approve.call(trip: it, user: admin, trip_value: 1) } # all decided: queued in the Invoice Log
    after&.call(Booking.find(booking.id))
  end
  tick = ->(item, ref, note = nil) { InvoiceLog::MarkDone.call(item:, user: admin, reference: ref, note:) }
  item_of = ->(booking) { InvoiceLogItem.find_by!(booking:, kind: "invoice") }

  record.("IC-LOG-OPEN", today + 14, "09:00")
  record.("IC-LOG-DONE", today + 18, "08:30") do |b|
    item = item_of.(b)
    tick.(item, "XERO-INV-1001", "Made in Xero, emailed to Jasmine")
    invoice = item.client_invoice.reload
    money = ClientInvoices::Money.new(invoice:, user: admin)
    money.pay!(amount: (invoice.total / 2).round(2), method: "Bank Transfer", reference: "MIPL-PAY-5521")
    money.credit!(amount: 20, reason: "Goodwill: late pick-up last month")
    tick.(InvoiceLogItem.find_by!(client_invoice: invoice.credit_notes.reload.first), "XERO-CN-0007")
  end
  record.("IC-LOG-CANCEL", today + 1, "19:00") do |b|
    item = item_of.(b)
    tick.(item, "XERO-INV-1002")
    invoice = item.client_invoice.reload
    ClientInvoices::Money.new(invoice:, user: admin).pay!(amount: invoice.total, method: "PayNow", reference: "MIPL-PAYNOW-0091")
    Bookings::Cancel.call(booking: Booking.find(b.id), choice: Bookings::Cancel.choice(Booking.find(b.id), "booking"), actor: admin, source: "os", mode: "done",
                          requested_by_name: "Jasmine Koh", how: "email", reason: "Event called off")
  end
end

puts "Invoice Log: Island Coaches on Manual invoicing (finance@islandcoaches.sg), IC-LOG-* bookings with open and done items"
