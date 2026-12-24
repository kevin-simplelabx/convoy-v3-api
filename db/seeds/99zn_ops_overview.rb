# Ops Overview sample (V5-D3): a one-off Google transfer of today (label seed-ops-standby, one per seed day) starting about
# 30 min from now on a bus whose default driver has no sample Driver app account. The trip has a separate standby bay near
# Point 1; the driver started and tapped Arrive at Standby Location, and the bus reports from the bay → trip status At
# Standby Area ("report by"), device Online. The other steps and device statuses come from the Live Map sample (98) and
# School Live (56). Safe to run twice: a day that already has the sample is left alone; too late in the day = no sample.
with_company("SD") do
  Time.use_zone(ActsAsTenant.current_tenant.timezone) do
    now = Time.current
    today = now.to_date
    label = "seed-ops-standby"
    start = now + 30.minutes
    minute = (start.hour * 60) + (start.min / 5 * 5)
    next if Trip.kept.exists?(label:, starts_on: today) || start.to_date != today || minute + 40 > 1439

    admin = User.find_by!(email: "ops@simpledrive.sg")
    busy = TripOccurrence.where(date: today).where.not(status: LiveMap::NOT_DRIVEN).where.not(vehicle_id: nil)
                         .where("starts_at < ? AND COALESCE(ended_at, ends_at) > ?", now + 80.minutes, now - 15.minutes).select(:vehicle_id)
    bus = Vehicle.kept.where(operator_id: nil).where.not(id: busy).order(:plate).to_a
                 .find { |v| (d = v.default_driver_on(today)) && d.driver_account_id.nil? }
    next puts("  Ops Overview sample: no free bus with a driver") unless bus

    from = { name: "Tanjong Pagar MRT", address: "120 Maxwell Road, Singapore 069119", lat: 1.2764, lng: 103.8458 }
    to = { name: "Mapletree Business City", address: "70 Pasir Panjang Road, Singapore 117371", lat: 1.2747, lng: 103.7993 }
    bay = { location: "Maxwell Road bus bay", minutes: 15, lat: 1.2790, lng: 103.8445, note: "Wait with the engine off" }
    trip = Trip.new(label:)
    Trips::Save.call(trip:, user: admin, attributes: {
      kind: "ad_hoc", client_id: Client.kept.find_by!(name: "Google Asia Pacific").id, title: "Tanjong Pagar to MBC Transfer", starts_on: today,
      start_time: Clock.hm(minute), end_time: Clock.hm(minute + 40), price: 80, pax: 10,
      stops_attributes: [ from.merge(position: 0, use: "pu"), to.merge(position: 1, use: "do") ], standby_attributes: bay,
      vehicle_requirements_attributes: [ { vehicle_type_id: (VehicleTypes::ForVehicle.type_of(bus, VehicleTypes::ForVehicle.types) || VehicleType.first).id, count: 1 } ],
      vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: bus.id } ]
    })
    run = TripOccurrence.find_by(trip:, date: today) or next
    Occurrences::DriverProgress.call(run, :start, at: now - 8.minutes)
    OccurrenceLegEvent.find_or_create_by!(occurrence_id: run.id, occurrence_date: run.date, kind: "standby") { it.trip_leg = trip.standby }
                      .update!(arrived_at: now - 3.minutes)
    device = bus.tracking_devices.first
    Telematics::Ping.call(device:, at: now - 5.seconds, lat: bay[:lat], lng: bay[:lng], speed_kmh: 0) if device
    puts "  Ops Overview sample: #{bus.plate} waiting at #{bay[:location]}"
  end
end
