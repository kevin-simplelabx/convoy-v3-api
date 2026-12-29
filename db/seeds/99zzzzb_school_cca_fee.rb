# Two small schools for the School Bus fares of 2026-12-29:
# - Siglap Hill Primary School: the CCA bus is charged per billing period (S$660 a year, S$60 a month). Two of its three riders take it,
#   so their Family Bills have a "CCA bus" line; a parent asks for the CCA bus (change of service, S$150 to S$210);
# - Marine Vista School: the school pays per student, so a move with a higher fare is confirmed without asking the parent.
# A route has a cover bus booked across the date of a later change (a student who stops), and stays on it.
# Idempotent: skipped once the first school is there.
with_company("SD") do
  next if School.exists?(name: "Siglap Hill Primary School")

  admin = User.find_by!(email: "ops@simpledrive.sg")
  today = Date.current
  start = today.beginning_of_year
  days = BusRequests::Days.new
  stops = [ [ "Blk 11 Siglap Road", 1.3125, 103.9260, "460011" ], [ "Blk 40 Marine Terrace", 1.3055, 103.9165, "440040" ] ]

  make = lambda do |name, payer:, prefix:, kids:|
    school = School.create!(name:, lat: 1.3095, lng: 103.9230, postal: "455001", address: "1 #{name}")
    year = AcademicYears::Create.call(school:, start_year: start.year, start_month: 1)
    year.terms.first.update!(starts_on: start + 3, ends_on: Date.new(start.year, 5, 28))
    year.terms.second.update!(starts_on: Date.new(start.year, 6, 28), ends_on: Date.new(start.year, 12, 31))
    SchoolSetup.lock!(school:, year:, section: :calendar, user: admin)
    FareTables::Save.call(year, { payer:, bill_to: ({ name:, email: "finance@example.com" } if payer == "school"), basis: "distance", trip: "both", cycle: "month",
                                  months: (1..12).to_a - [ 6 ], distribution: "bill", one_way: { type: "custom" }, tiers: [ { max_km: 1, fare: 150, one_way_fare: 95 }, { fare: 180, one_way_fare: 115 } ],
                                  cca: { on: true, per: "period", price: "fixed", fixed: 660, split: "equal", riders: {} } }, user: admin)
    SchoolSetup.lock!(school:, year:, section: :fares, user: admin)
    family = nil
    riders = kids.each_with_index.map do |(kid, cca), i|
      place = stops[i % stops.size]
      rider = school.riders.create!(rid: "#{prefix}-#{i + 1}", name: kid, grade: "P#{i + 2}", address: place[0], lat: place[1], lng: place[2], postal: place[3], source: "manual",
                                    starts_on: start, cca_days: cca ? [ 2, 4 ] : [], parent_name: "Parent of #{kid}", parent_contact: "+65 9660 120#{i}")
      family = school.families.create!(code: Family.next_code(school), name: "#{kid.split.first.upcase} Family", source: "console")
      FamilyRider.create!(family:, school:, rid: rider.rid)
      rider
    end
    { "am" => %w[06:50 07:20], "pm" => %w[13:40 14:10] }.each do |session, (from, to)|
      plan = school.plans.create!(name: "Year #{start.year} #{session.upcase}", session:, effective_from: start, in_use: true, adopted_at: Time.current, adopted_by: admin)
      route = plan.routes.create!(number: 1, label: "#{session.upcase} 1", start_time: from, end_time: to, student_seats: 13, bus_type: "SMALL_13", riders_count: riders.size)
      riders.group_by(&:address).values.each_with_index do |list, i|
        stop = route.stops.create!(position: i, name: list.first.address, scheduled_time: Clock.hm(Clock.minutes(session == "am" ? from : to) + (session == "am" ? i * 10 : (i - 1) * 10)),
                                   lat: list.first.lat, lng: list.first.lng, riders_count: list.size)
        list.each { SchoolRouteRider.create!(school_route: route, stop:, rid: it.rid) }
      end
    end
    [ school, year, riders ]
  end

  ActiveRecord::Base.transaction do
    school, year, riders = make.("Siglap Hill Primary School", payer: "parents", prefix: "SH", kids: [ [ "Ong Kai Jie", true ], [ "Chia Hui En", true ], [ "Yap Zi Rui", false ] ])
    ask = lambda do |to, ay, kind, rider, **attrs|
      to.bus_requests.create!(academic_year: ay, kind:, source: "sample", submitted_at: 1.day.ago, school_rider: rider, child_name: rider.name, level: rider.grade, parent_name: rider.parent_name,
                              parent_phone: rider.parent_contact, address: rider.address, postal: rider.postal, lat: rider.lat, lng: rider.lng, **attrs)
    end
    from = days.next_working(today + 14)
    ask.(school, year, "svc", riders.last, effective_on: from, start_on: from, old_am: true, old_pm: true, old_cca: false, cca: true, current_fare: 150, estimate: 210)

    cover = Vehicle.kept.where.not(id: TripOccurrence.where(date: today..today + 40).where.not(vehicle_id: nil).select(:vehicle_id)).order(:id).first
    route = school.plans.find_by!(session: "am").routes.first
    route.replacements.create!(vehicle: cover, starts_on: from - 5, ends_on: from + 12, arranged_by: "us", daily_rate: 120, reason: "Regular bus in the workshop", created_by: admin) if cover
    stop = ask.(school, year, "stop", riders.second, last_on: from, stop_why: "move", current_fare: 210)
    BusRequests::ConfirmStop.call(stop, last_on: from, note: nil, user: admin)

    paid, paid_year, students = make.("Marine Vista School", payer: "school", prefix: "MV", kids: [ [ "Teh Jia Hui", false ], [ "Sim Wei Xuan", true ] ])
    move = ask.(paid, paid_year, "adr", students.first, effective_on: from, current_fare: 150, old_address: students.first.address, address: "Blk 60 Marine Drive", postal: "440060", lat: 1.3035, lng: 103.9120)
    BusRequests::ConfirmChange.call(move, amount: BusRequests::Fare.base(move)[:amount], stop: "Blk 60 Marine Drive", note: nil, user: admin)
    Occurrences::Sync.call(routes: SchoolRoute.joins(:plan).where(school_plans: { school_id: [ school.id, paid.id ] }).pluck(:id), from: today)
    puts "CCA fee: #{school.name} (S$60 a month), #{paid.name} (school pays, #{move.child_name} #{move.reload.status})"
  end
end
