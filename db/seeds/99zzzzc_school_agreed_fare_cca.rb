# Lau Jun Wei at Siglap Hill Primary School (99zzzzb): a fare of S$190 agreed without the CCA bus, which he takes now, so his Family
# Bills are S$190 + CCA bus S$60 = S$250. Idempotent: skipped once he is on the rider list.
with_company("SD") do
  school = School.find_by(name: "Siglap Hill Primary School") or next
  next if school.riders.exists?(rid: "SH-4")

  first = school.riders.find_by!(rid: "SH-1")
  start = first.starts_on
  ActiveRecord::Base.transaction do
    rider = school.riders.create!(**first.slice(:address, :postal, :lat, :lng, :source, :grade).symbolize_keys, rid: "SH-4", name: "Lau Jun Wei", starts_on: start, cca_days: [ 2, 4 ],
                                  parent_name: "Lau Siew Ling", parent_contact: "+65 9660 1210")
    family = school.families.create!(code: Family.next_code(school), name: "LAU Family", source: "console")
    FamilyRider.create!(family:, school:, rid: rider.rid)
    SchoolRouteRider.where(school_route_id: SchoolRoute.joins(:plan).where(school_plans: { school_id: school.id, in_use: true }).select(:id), rid: first.rid).includes(:stop, :school_route).find_each do |seat|
      SchoolRouteRider.create!(school_route: seat.school_route, stop: seat.stop, rid: rider.rid)
      seat.stop.increment!(:riders_count)
      seat.school_route.increment!(:riders_count)
    end
    req = school.bus_requests.create!(academic_year: school.academic_years.first, kind: "new", source: "sample", status: "Active", submitted_at: start - 30, child_name: rider.name, level: rider.grade,
                                      parent_name: rider.parent_name, parent_phone: rider.parent_contact, address: rider.address, postal: rider.postal, lat: rider.lat, lng: rider.lng, start_on: start,
                                      school_rider: rider, family:, rider_patched_on: start, planned_at: start, planned_ok: true)
    req.offer!(amount: 190, base: 150, cca_amount: 0, unit: "month", reason: "The stop is off the route", from_on: start, offered_at: start - 20, offered_by: User.find_by!(email: "ops@simpledrive.sg"),
               accepted_amount: 190, accepted_at: start - 19)
  end
  # Plans.resync queues this for after commit (a real job, async in dev; never run by RSpec's job test adapter), so a seed
  # script run inside a spec needs the occurrences in sync right away: sync them directly, as 99zzzzb does.
  Occurrences::Sync.call(routes: SchoolRoute.joins(:plan).where(school_plans: { school_id: school.id }).pluck(:id), from: Date.current)
  puts "Agreed fare + CCA bus: Lau Jun Wei, S$190 + S$60"
end
