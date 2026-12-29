# St. Stephen's: a stop inserted later by a Change of Address / Service (Plans::ApplyChange#insert, V9-E4, 99zzz) is not
# in the Term 4 library (52_school_stops: seeded too early to see it) and never gets a stop_point_id on its own (the ad-hoc
# insert has no Stop Library step). Register it from the bus request that named it (new_stop), so Stop ID and the Library
# page still find it; safe to run again (skips a stop already linked).
with_company("SD") do
  admin = User.find_by!(email: "ops@simpledrive.sg")
  school = School.find_by!(name: "St. Stephen's School")
  library = school.school_stops.includes(stop: :points).map(&:stop).index_by(&:name)
  SchoolRouteStop.joins(route: :plan).where(school_plans: { school_id: school.id }, stop_point_id: nil).find_each do |rs|
    stop = library[rs.name]
    if stop.nil?
      req = school.bus_requests.where(new_stop: rs.name).where.not(lat: nil).order(:submitted_at).last or next

      stop = Stops::Save.call({ name: rs.name, points: [ { usage: "both", sizes: %w[S M], primary: true, lat: req.lat, lng: req.lng } ] }, user: admin, school:)
      library[rs.name] = stop
    end
    point = stop.points.find(&:primary) or next
    rs.update!(stop:, stop_point: point, lat: point.lat, lng: point.lng)
  end
end
