# Bus Service Requests confirmed on the map (V9-E2 / E3) at St. Stephen's School:
# - Wong Zi Xuan: a new service accepted with the seat held; the route plans change once the first invoice is paid, and the
#   other parents are not told;
# - a rider who moves in about 6 weeks: on the route plans from that date, the drivers told a week before (Tell Now), See on
#   Route Plans, "On the Route Plans" in the list.
# After 99zzzz (its requests look for a bus on the plans as they are). Idempotent: skipped once Wong Zi Xuan's request is there.
with_company("SD") do
  admin = User.find_by!(email: "ops@simpledrive.sg")
  school = School.find_by!(name: "St. Stephen's School")
  next if school.bus_requests.exists?(child_name: "Wong Zi Xuan")

  now = Time.current
  days = BusRequests::Days.new
  year = school.academic_years.find_by!(key: "2026")
  stops = SchoolRouteStop.joins(route: :plan).where(school_plans: { id: school.plans.where(session: "am", in_use: true) }).where.not(lat: nil).order(:id).to_a
  next if stops.size < 2

  start = days.next_working(Date.current + 14)
  fresh = school.bus_requests.create!(academic_year: year, kind: "new", source: "sample", submitted_at: now - 2.days, child_name: "Wong Zi Xuan", parent_name: "Wong Li Na",
                                      parent_phone: "+65 9447 3120", parent_email: "wong.li.na@example.com", level: "P3", start_when: "pref", start_on: start,
                                      address: "Blk 12 Bedok South Ave 2", postal: "460012", lat: stops.first.lat + 0.0006, lng: stops.first.lng + 0.0006)
  fresh.log!("Requested in the Convoy App", by: "Parent", at: fresh.submitted_at)
  begin
    BusRequests::Accept.call([ fresh ], user: admin, tell: { others_mode: "none" })
  rescue ApplicationService::Error => e
    puts "  #{fresh.child_name}: #{e.message}"
  end

  asked = school.bus_requests.where.not(school_rider_id: nil).select(:school_rider_id)
  rider = SchoolRider.of_school_on(school, Date.current).where(rid: stops.last.route.riders.pluck(:rid), am: true, pm: true).where.not(id: asked).order(:rid).first
  if rider
    move = days.next_working(Date.current + 42)
    address = "Blk 27 New Upper Changi Road"
    adr = school.bus_requests.create!(academic_year: year, kind: "adr", source: "sample", submitted_at: now - 3.days, school_rider: rider, child_name: rider.name, level: rider.grade,
                                      parent_name: rider.parent_name, parent_phone: rider.parent_contact, effective_on: move, current_fare: 420, old_address: rider.address,
                                      old_postal: rider.postal, address:, postal: "461027", lat: stops.last.lat + 0.0012, lng: stops.last.lng - 0.001)
    adr.log!("Change of address requested in the Convoy App", by: "Parent", at: adr.submitted_at)
    begin
      BusRequests::ConfirmChange.call(adr, amount: 400, reason: "One stop fewer for the bus", note: nil, stop: address, user: admin,
                                           tell: { driver_mode: "at", driver_at: (days.next_working(move - 9).in_time_zone + 18.hours).iso8601, others_mode: "now" })
    rescue ApplicationService::Error => e
      puts "  #{adr.child_name}: #{e.message}"
    end
  end
  puts "Requests on the map: #{fresh.child_name} (#{fresh.reload.status}), #{adr&.child_name} (#{adr&.reload&.status})"
end
