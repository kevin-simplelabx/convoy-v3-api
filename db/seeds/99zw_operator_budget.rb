# V7-G3: recurring Ad Hoc / Charter trips on Hup Seng's PC7475L with an Operator Budget: a two-way one per month covering
# both ways (each run gets half a day's share) and a one-way one per day. Safe to run twice (found by label).
with_company("SD") do
  admin = User.find_by!(email: "ops@simpledrive.sg")
  google = Client.kept.find_by!(name: "Google Asia Pacific")
  monday = Date.current.next_occurring(:monday)
  van = VehicleType.find_by!(key: "van")
  bus = Vehicle.kept.find_by!(plate: "PC7475L")
  home = { name: "one-north MRT", use: "pu", lat: 1.2996, lng: 103.7874, address: "one-north MRT Station, Singapore 138648" }
  office = { name: "Mapletree Business City", use: "do", lat: 1.2747, lng: 103.7993, address: "70 Pasir Panjang Road, Singapore 117371" }
  trip = lambda do |title, start_time, end_time, **attrs|
    { kind: "ad_hoc", client_id: google.id, title:, starts_on: monday, days: [ 1, 2, 3, 4, 5 ], end_mode: "never",
      start_time:, end_time:, pax: 10, price: 90,
      stops_attributes: [ { position: 0, **home }, { position: 1, **office } ],
      vehicle_requirements_attributes: [ { vehicle_type_id: van.id, count: 1 } ],
      vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: bus.id } ], **attrs }
  end

  unless Trip.kept.exists?(label: "seed-budget-month")
    Trips::Save.call(trip: Trip.new(label: "seed-budget-month"), user: admin,
                     attributes: trip.call("Google Early Shift (Monthly Budget)", "06:15", "06:45",
                                           operator_cost: 3150, operator_cost_basis: "month", operator_cost_way: "both"),
                     return_attributes: { start_time: "15:15", end_time: "15:45",
                                          stops_attributes: [ { position: 0, **office, use: "pu" }, { position: 1, **home, use: "do" } ] })
  end

  unless Trip.kept.exists?(label: "seed-budget-day")
    Trips::Save.call(trip: Trip.new(label: "seed-budget-day"), user: admin,
                     attributes: trip.call("Google Lunch Run (Daily Budget)", "12:00", "12:30", operator_cost: 110, operator_cost_basis: "day"))
  end
end
