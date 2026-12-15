# V4-B4: a Corporate Shuttle named by its Route Label (no Trip Name) on Hup Seng's PD2030P with a monthly Operator
# Budget (only a pre-fill: its runs get no operator cost until pay is agreed on the Assign page), and an Ad Hoc / Charter
# with a time at each stop (the pick-up's time is the start, the drop-off's the end). Safe to run twice (found by label).
with_company("SD") do
  admin = User.find_by!(email: "ops@simpledrive.sg")
  google = Client.kept.find_by!(name: "Google Asia Pacific")
  monday = Date.current.next_occurring(:monday)

  unless Trip.kept.exists?(label: "seed-budget-shuttle")
    Trips::Save.call(trip: Trip.new(label: "seed-budget-shuttle"), user: admin, attributes: {
      kind: "corporate_shuttle", client_id: google.id, route_label: "HFX", route_color: "#1E8E3E", starts_on: monday - 7,
      days: [ 1, 2, 3, 4, 5 ], end_mode: "never", price_basis: "month", trip_value: 1,
      operator_cost: 3800, operator_cost_basis: "month",
      stops_attributes: [
        { position: 0, name: "Mapletree Business City", use: "pu", lat: 1.2747, lng: 103.7993, address: "70 Pasir Panjang Road, Singapore 117371" },
        { position: 1, name: "HarbourFront MRT Exit B", use: "do", lat: 1.2653, lng: 103.8209, address: "1 Maritime Square, Singapore 099253" }
      ],
      vehicle_requirements_attributes: [ { vehicle_type_id: VehicleType.find_by!(key: "c40").id, count: 1 } ],
      runs_attributes: [
        { direction: 1, position: 0, times: %w[17:30 17:50], slots_attributes: [ { slot_no: 1, vehicle_id: Vehicle.kept.find_by!(plate: "PD2030P").id } ] },
        { direction: 1, position: 1, times: %w[18:15 18:35], slots_attributes: [ { slot_no: 1, vehicle_id: Vehicle.kept.find_by!(plate: "PD2030P").id } ] }
      ],
      price_table: [ { row: "all", col: "all", amount: 5200 } ]
    })
  end

  unless Trip.kept.exists?(label: "seed-stop-times")
    Trips::Save.call(trip: Trip.new(label: "seed-stop-times"), user: admin, attributes: {
      kind: "ad_hoc", client_id: google.id, title: "Google Guests: Marina Bay to Changi", starts_on: monday + 3,
      start_time: "10:00", end_time: "11:00", pax: 11, price: 280,
      stops_attributes: [
        { position: 0, name: "Marina Bay Sands", use: "pu", scheduled_time: "10:00", lat: 1.2834, lng: 103.8607, address: "10 Bayfront Avenue, Singapore 018956" },
        { position: 1, name: "Gardens by the Bay", use: "both", scheduled_time: "10:20", lat: 1.2816, lng: 103.8636, address: "18 Marina Gardens Drive, Singapore 018953" },
        { position: 2, name: "Changi Airport T3", use: "do", scheduled_time: "11:05", lat: 1.3554, lng: 103.9862, address: "65 Airport Boulevard, Singapore 819663" }
      ],
      vehicle_requirements_attributes: [ { vehicle_type_id: VehicleType.find_by!(key: "van").id, count: 1 } ],
      vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: Vehicle.kept.find_by!(plate: "PD1125G").id } ]
    })
  end
end
