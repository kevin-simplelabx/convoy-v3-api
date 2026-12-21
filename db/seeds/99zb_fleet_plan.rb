# V4-F1 / V6-E1: Plan (Trips > Plan) for SimpleDrive: goals and costs in three size bands (up to 15 seats, 16–35, 36 and up), records
# first with Use Records switched off on parking (the standard counts there), own diesel rates; where three drivers keep the bus (one
# with a change of place, one with no map pin), a depot on two buses with no default driver, and the company depot with its pin. Two
# maintenance samples for the records-first rule: PD3318K has a service done 2 months ago (cost and 1,000+ km in 6 months: its
# maintenance per km comes from its records), PD4472H a warranty check with no cost (too few records: the standard counts). Our own
# figures. The settings are written once (a company that already has a settings row, made by a first read or edited, is left alone);
# the places are found by bus / driver and date, the visits by bus and date.
with_company("SD") do
  company = Company.find_by!(code: "SD")

  unless FleetPlanSetting.exists?
    FleetPlan::SaveSettings.call(setting: FleetPlanSetting.current, attributes: {
      target_small: 7500, target_mid: 8500, target_big: 10_000, stretch_pct: 20,
      fixed: {
        "instalment" => { s: 3200, m: 4200, b: 5200 }, "insurance" => { s: 2000, m: 2600, b: 3200 },
        "road_tax" => { s: 600, m: 850, b: 1100 }, "parking" => { s: 150, m: 200, b: 250, use_records: false },
        "inspection" => { s: 360, m: 420, b: 480 }, "gps" => { s: 25, m: 28, b: 30 }, "washing" => { s: 120, m: 160, b: 200 }
      },
      rates: { "diesel" => { m: { energy: 0.50 }, b: { energy: 0.62 } } }
    })
  end

  # The company depot (address from the driver app sample, 36_driver_accounts) gets its map pin.
  company.update!(depot_address: "12 Tuas Avenue 8, Singapore 639226 (office at the wash bay)", depot_lat: 1.2994, depot_lng: 103.6358) if company.depot_lat.nil?

  admin = User.find_by(email: "ops@simpledrive.sg")
  place = lambda do |owner, starts_on, address, pin|
    record = owner.is_a?(Driver) ? owner.parkings.find_or_initialize_by(starts_on:) : owner.depots.find_or_initialize_by(starts_on:)
    record.update!(address:, lat: pin&.first, lng: pin&.last, created_by: admin, company_id: company.id) unless record.persisted?
  end

  { "Eric Pang" => [ [ "2026-01-01", "Blk 412 Bedok North Ave 2 car park", [ 1.3268, 103.9345 ] ], [ "2026-09-01", "Tampines St 81 car park", [ 1.3501, 103.9346 ] ] ],
    "Frankie Ho" => [ [ "2026-01-01", "Jurong East St 21 car park", [ 1.3470, 103.7360 ] ] ],
    "Ah Beng" => [ [ "2026-01-01", "Woodlands Ave 6 car park", nil ] ] }.each do |name, entries|
    driver = Driver.kept.find_by(name:) or next
    entries.each { |on, address, pin| place.(driver, Date.iso8601(on), address, pin) }
  end

  { "PD3318K" => [ "Sengkang East Way car park", [ 1.3915, 103.8958 ] ], "PD4472H" => [ "Ang Mo Kio Ave 6 car park", [ 1.3726, 103.8466 ] ] }.each do |plate, (address, pin)|
    vehicle = Vehicle.kept.own.find_by(plate:) or next
    place.(vehicle, Date.new(2026, 1, 1), address, pin)
  end

  # Maintenance per km from records (V6-E1): a service with a cost on PD3318K, its odometer read from its fuel log that day, so the
  # bus passes (1+ completed visit, cost above 0, 1,000+ km in 182 days); a no-cost warranty check on PD4472H stays short.
  shop = Workshop.find_by(name: "Ah Huat Motor Works")
  [ [ "PD3318K", 60, "service", [ [ "part", "Engine oil 5W-30", 6, 14 ], [ "part", "Oil filter", 1, 18 ], [ "part", "Brake pads (front)", 1, 145 ], [ "labour", "Labour", 2, 60 ] ] ],
    [ "PD4472H", 20, "repair", [ [ "labour", "Warranty check: aircon noise (no charge)", 1, 0 ] ] ] ].each do |plate, days_ago, kind, lines|
    bus = Vehicle.kept.own.find_by(plate:) or next
    date = Date.current - days_ago
    next if shop.nil? || MaintenanceVisit.exists?(vehicle: bus, date:)

    odometer = FuelEntry.where(vehicle: bus, date: ..date).where("odometer > 0").order(:date).last&.odometer or next
    Maintenance::Save.call(visit: MaintenanceVisit.new, user: admin, attributes: {
      vehicle_id: bus.id, date:, start_time: "09:00", end_time: "11:30", workshop_id: shop.id, address: shop.address, kind:,
      status: "completed", odometer: odometer + 25,
      lines_attributes: lines.each_with_index.map { |(type, desc, qty, unit), i| { position: i, line_type: type, description: desc, quantity: qty, unit_price: unit } }
    })
  end
end
