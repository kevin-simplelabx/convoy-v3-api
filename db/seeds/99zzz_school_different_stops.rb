# Different morning and afternoon stops (V9-E4) and the fares of a request as a log (V9-R8) at St. Stephen's School. Its Bus
# Fares charge half of each 2-way fare, added up, and three requests wait on the Requests page:
# - Wee Kai Lin: a new service, picked up in Bedok and dropped off in Tampines;
# - a rider whose afternoon only moves to Tampines, with the fare the parent accepted when sending it;
# - a rider whose first offer the parent refused; the second one is waiting, at the old fare from a later date.
# Idempotent: skipped once Wee Kai Lin's request is there (a rule picked since then stays).
with_company("SD") do
  admin = User.find_by!(email: "ops@simpledrive.sg")
  school = School.find_by!(name: "St. Stephen's School")
  next if school.bus_requests.exists?(child_name: "Wee Kai Lin")

  year = school.academic_years.find_by!(key: "2026")
  year.fare_table.update!(different_stops: "half_each")
  now = Time.current
  days = BusRequests::Days.new
  move = days.next_working(Date.current + 21)
  bedok = { address: "Blk 101 Bedok North", postal: "460100", lat: 1.32, lng: 103.92 }
  tampines = { address: "Blk 860 Tampines", postal: "460322", lat: 1.344, lng: 103.938 }

  split = school.bus_requests.create!(
    academic_year: school.academic_years.find_by!(key: "2027"), kind: "new", source: "sample", submitted_at: now - 1.day, child_name: "Wee Kai Lin",
    parent_name: "Wee Hui Ling", parent_phone: "+65 9445 2210", parent_email: "wee.hui.ling@example.com", level: "P2", start_when: "first",
    start_on: BusRequests.mid_settings(school.academic_years.find_by!(key: "2027")).start, **bedok, **tampines.transform_keys { :"dropoff_#{it}" }
  )
  split.log!("Requested in the Convoy App, with a different drop-off", by: "Parent", at: split.submitted_at)

  afternoon, later = SchoolRider.of_school_on(school, Date.current).where(rid: %w[S-1036 S-1038]).order(:rid).to_a
  adr = lambda do |r, at, **o|
    req = school.bus_requests.create!({ kind: "adr", source: "sample", submitted_at: at, academic_year: year, school_rider: r, child_name: r.name, level: r.grade,
                                        parent_name: r.parent_name, parent_phone: r.parent_contact, effective_on: move, current_fare: 420,
                                        old_address: r.address, old_postal: r.postal }.merge(tampines, o))
    req.log!("Change of address requested in the Convoy App", by: "Parent", at:)
    req
  end

  req = adr.(afternoon, now - 2.days, am: false, pm: true, stay_address: afternoon.address, stay_postal: afternoon.postal, stay_lat: afternoon.lat, stay_lng: afternoon.lng)
  fare = BusRequests::Fare.base(req)
  req.update!(estimate: fare[:amount])
  req.fare_offers.create!(company: school.company, source: "app", amount: fare[:amount], base: fare[:amount], unit: "month", different_stops: fare[:quote].rule,
                          from_on: move, offered_at: now - 2.days, accepted_amount: fare[:amount], accepted_at: now - 2.days)

  refused = adr.(later, now - 5.days)
  BusRequests::ConfirmChange.call(refused, amount: 520, reason: "The new stop is on a longer route", note: nil, stop: "Blk 860 Tampines", user: admin)
  BusRequests::Agree.call(refused, yes: false)
  BusRequests::ConfirmChange.call(refused, amount: 420, note: "A closer bus takes the child from this date", stop: "Blk 860 Tampines", from: move + 7, user: admin)

  puts "Different stops: #{split.child_name} (new), #{afternoon.name} (afternoon moves), #{later.name} (second offer waiting)"
end
