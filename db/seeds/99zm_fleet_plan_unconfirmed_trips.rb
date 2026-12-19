# V5-C2: one Plan Unconfirmed Trip for SimpleDrive (a quote waiting for the client), Mon–Fri 10:00–11:30, on the first own bus (by
# plate) that is free then on the coming Monday. Found by title, so a second run changes nothing.
with_company("SD") do
  title = "Business park mid-morning shuttle (quote)"
  next if FleetPlanUnconfirmedTrip.exists?(title:)

  monday = Date.current.next_occurring(:monday)
  busy = FleetPlan::Live.call(date: monday, money: false).select { it.vehicle_id && it.start < 690 && it.finish > 600 }.to_set(&:vehicle_id)
  bus = Vehicle.kept.own.order(:plate).find { busy.exclude?(it.id) }
  FleetPlanUnconfirmedTrip.create!(title:, client_name: "Mapletree Business City", kind: "corporate_shuttle", start_time: "10:00", end_time: "11:30",
                                   days: [ 1, 2, 3, 4, 5 ], from_text: "Pasir Panjang MRT", to_text: "Mapletree Business City", seats: 13,
                                   monthly_price: 4800, vehicle: bus, note: "Quote sent 18/12, waiting for the client",
                                   created_by: User.find_by(email: "ops@simpledrive.sg"))
end
