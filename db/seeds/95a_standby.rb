# Standby Area samples (V2 27/11/2026, tasks B7 + B8). Convoy OS: Dr Rachel Lim's airport arrival reports at its first
# pick-up point (Changi T3) 20 min early; the Google booking's way back reports at its first pick-up point too. Driver app (Eric Pang): the 14:00 MBC transfer waits at a separate bus bay
# (Arrive at Standby Location, Go to Point 1, Skip), the 16:00 NYP run reports at Point 1 (no standby step).
# Trip History: three one-off runs of Eric's yesterday driven through DriverApp::Drive: reported at Point 1 4 min late
# but on time for the pick-up, a separate standby reported on time, a separate standby skipped.
with_company("SD") do
  admin = User.find_by!(email: "ops@simpledrive.sg")
  set_standby = lambda do |trip, attrs|
    next if trip.nil? || trip.standby

    Trips::Save.call(trip:, user: admin, attributes: { standby_attributes: attrs })
  end

  set_standby.(Trip.kept.find_by(label: "seed-airport-arrival"), { same: true, minutes: 20 })
  set_standby.(Trip.kept.find_by(label: "seed-driver-transfer"),
               { location: "MBC Tower 1 Bus Bay", minutes: 15, lat: 1.2752, lng: 103.7989, address: "10 Pasir Panjang Road, Singapore 117438",
                 note: "Wait beside the taxi stand, engine off" })
  set_standby.(Trip.kept.find_by(label: "seed-driver-contractor"), { same: true, minutes: 15 })

  booked = BookingTrip.joins(:booking).where(bookings: { po_number: "PO-GA-2026-131" }, kind: "two_way").first
  booked.standbys.create!(company_id: booked.company_id, leg: "back", same: true, minutes: 10) if booked && booked.standby("back").nil?
end

with_company("SD") do
  admin = User.find_by!(email: "ops@simpledrive.sg")
  eric = Driver.find_by!(phone: "+6592104100")
  account = DriverAccount.for_phone!(eric.phone).tap(&:link_memberships!)
  bus = Vehicle.kept.find_by!(plate: "PD997M")
  type = VehicleType.find_by!(key: "van")
  client = Client.kept.find_by!(name: "Google Asia Pacific")
  day = Date.current - 1
  mbc = { name: "Mapletree Business City", address: "70 Pasir Panjang Road, Singapore 117371", lat: 1.2747, lng: 103.7993 }
  samples = {
    "seed-standby-first-point" => { title: "Kallang to MBC Early Shift", start: "05:30", end: "06:10", standby: { same: true, minutes: 15 },
                                    from: { name: "Kallang MRT", address: "5 Kallang Bahru, Singapore 339335", lat: 1.3114, lng: 103.8714 } },
    "seed-standby-bay" => { title: "Labrador to MBC Shuttle Cover", start: "06:30", end: "06:50",
                            standby: { location: "Labrador Park bus bay", minutes: 10, lat: 1.2725, lng: 103.8021 },
                            from: { name: "Labrador Park MRT", address: "730 Telok Blangah Road, Singapore 109023", lat: 1.2722, lng: 103.8025 } },
    "seed-standby-skipped" => { title: "Bukit Merah to MBC Cover", start: "07:00", end: "07:20",
                                standby: { location: "Bukit Merah Bus Interchange", minutes: 15, lat: 1.2847, lng: 103.8172 },
                                from: { name: "Redhill MRT", address: "925 Tiong Bahru Road, Singapore 158792", lat: 1.2896, lng: 103.8167 } }
  }
  samples.each do |label, s|
    next if Trip.kept.exists?(label:)

    Trips::Save.call(trip: Trip.new(label:), user: admin, attributes: {
      kind: "ad_hoc", client_id: client.id, title: s[:title], starts_on: day, start_time: s[:start], end_time: s[:end], price: 60, pax: 6,
      stops_attributes: [ s[:from].merge(position: 0, use: "pu"), mbc.merge(position: 1, use: "do") ], standby_attributes: s[:standby],
      vehicle_requirements_attributes: [ { vehicle_type_id: type.id, count: 1 } ], vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: bus.id } ]
    })
  end

  # [action, minutes after the planned start, params]
  steps = {
    "seed-standby-first-point" => [ [ :start, -30 ], [ :arrive, -11, { position: 0 } ], [ :leave, -2, { position: 0 } ],
                                    [ :arrive, 38, { position: 1 } ], [ :complete, 39 ] ],
    "seed-standby-bay" => [ [ :start, -25 ], [ :standby_arrive, -12 ], [ :standby_leave, -4 ], [ :arrive, -2, { position: 0 } ],
                            [ :leave, 1, { position: 0 } ], [ :arrive, 18, { position: 1 } ], [ :complete, 19 ] ],
    "seed-standby-skipped" => [ [ :start, -20 ], [ :standby_skip, -18 ], [ :arrive, -3, { position: 0 } ], [ :leave, 0, { position: 0 } ],
                                [ :arrive, 19, { position: 1 } ], [ :complete, 20 ] ]
  }
  steps.each do |label, list|
    trip = Trip.kept.find_by!(label:) # one-off: its date is the day of the first seed
    occ = TripOccurrence.find_by(trip:, date: trip.starts_on)
    raise "Standby samples: no #{label} run on #{trip.starts_on}" unless occ
    next if occ.driver_end == "completed"

    if occ.driver_id != eric.id || occ.started_at
      raise "Standby samples: #{label} on #{occ.date} is not Eric's undriven run (driver #{occ.driver_id}, started #{occ.started_at})"
    end

    if occ.completed? || occ.missed?
      OccurrenceStatusChange.where(occurrence_id: occ.id, occurrence_date: occ.date).delete_all
      occ.update_columns(status: "scheduled", completed_via: nil) # rubocop:disable Rails/SkipsModelValidations
    end
    list.each_with_index do |(action, minutes, params), i|
      DriverApp::Drive.call(account:, member: eric, occ: occ.reload, action:,
                            params: { client_id: Digest::UUID.uuid_v5(Digest::UUID::OID_NAMESPACE, "#{label}-#{occ.date}-#{i}"),
                                      at: (occ.starts_at + minutes.minutes).iso8601, **params.to_h })
    end
  end
  complete_past_runs
  puts "  Standby samples: #{samples.keys.join(', ')}"
end
