# V4-F1: Plan (Trips > Plan) for SimpleDrive: goals and costs (the standard fixed costs of a small and a big bus, a few lines taken from
# the buses' records, own diesel rate), where three drivers keep the bus (one with a change of place, one with no map pin), a depot on
# two buses with no default driver, and the company depot with its pin. Our own figures. The settings are written once (a company
# that already has a settings row, made by a first read or edited, is left alone); the places are found by bus / driver and date.
with_company("SD") do
  company = Company.find_by!(code: "SD")

  unless FleetPlanSetting.exists?
    FleetPlan::SaveSettings.call(setting: FleetPlanSetting.current, attributes: {
      target_small: 7500, target_big: 10_000, stretch_pct: 20,
      fixed: {
        "instalment" => { small: 3200, big: 5200 }, "insurance" => { small: 2000, big: 3200, source: "records" },
        "road_tax" => { small: 600, big: 1100, source: "records" }, "parking" => { small: 150, big: 250 },
        "inspection" => { small: 360, big: 480 }, "gps" => { small: 25, big: 30 }, "washing" => { small: 120, big: 200 }
      },
      rates: { "diesel" => { big: { energy: 0.62 } } }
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
end
