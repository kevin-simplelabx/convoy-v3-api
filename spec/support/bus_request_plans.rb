# A school with route plans in use for School Bus requests (V9-R4 / R7 / E1), signed in with the plans permission; road times
# are 2.5 min a km everywhere.
RSpec.shared_context "with bus request plans" do
  let(:company) { create(:company) }
  let(:user) { create(:user, company:, permissions: %w[plans]) }
  # AM: bus 1 along 1.33 (R1, R2 | R3), bus 2 along 1.36 (R4 | R5). PM: bus 1 only (R1, R3).
  let!(:f) do
    within_tenant(company) do
      school = School.create!(name: "Hill School", lat: 1.33, lng: 103.90)
      year = AcademicYears::Create.call(school:, start_year: 2026, start_month: 1)
      riders = { "R1" => [ "460101", 1.33, 103.95 ], "R2" => [ "460101", 1.33, 103.95 ], "R3" => [ "460130", 1.33, 103.93 ], "R4" => [ "560201", 1.36, 103.95 ], "R5" => [ "560230", 1.36, 103.92 ] }
               .to_h { |rid, (postal, lat, lng)| [ rid, school.riders.create!(rid:, name: "Child #{rid}", grade: "P3", postal:, lat:, lng:, source: "manual", address: "Blk #{postal[3..]}", am: true, pm: %w[R1 R3].include?(rid)) ] }
      am = plan(school, "am", [ [ "07:00", "07:30", 4, [ [ "East A", "07:00", 1.33, 103.95, %w[R1 R2] ], [ "East B", "07:15", 1.33, 103.93, %w[R3] ] ] ],
                                [ "06:55", "07:30", 3, [ [ "North A", "06:55", 1.36, 103.95, %w[R4] ], [ "North B", "07:12", 1.36, 103.92, %w[R5] ] ] ] ])
      pm = plan(school, "pm", [ [ "14:00", "14:30", 4, [ [ "East B", "14:14", 1.33, 103.93, %w[R3] ], [ "East A", "14:28", 1.33, 103.95, %w[R1] ] ] ] ])
      { school:, year:, riders:, am:, pm: }
    end
  end

  before do
    travel_to Time.zone.local(2026, 11, 2, 9, 0)
    sign_in_as(user)
    allow(Roads).to receive(:pairs).and_wrap_original do |_, pairs| # 2.5 min a km everywhere
      pairs.map { |a, b| [ Roads.round(a), Roads.round(b) ] }.uniq.to_h { |a, b| [ [ a, b ], { min: (Roads.straight_km(a, b) * 2.5).round(1), straight_line: false } ] }
    end
  end

  def plan(school, session, routes)
    p = school.plans.create!(name: "#{session.upcase} Plan 1", session:, effective_from: Date.new(2026, 10, 1), params: { "hardCap" => 60 })
    routes.each_with_index do |(from, to, seats, stops), i|
      r = p.routes.create!(number: i + 1, label: "#{session.upcase} #{i + 1}", start_time: from, end_time: to, student_seats: seats)
      stops.each_with_index do |(name, at, lat, lng, rids), n|
        stop = r.stops.create!(position: n, name:, scheduled_time: at, lat:, lng:, riders_count: rids.size)
        rids.each { SchoolRouteRider.create!(school_route: r, stop:, rid: it) }
      end
    end
    p
  end

  def request!(kind, rid = nil, **attrs)
    within_tenant(company) do
      rider = f[:riders][rid]
      f[:school].bus_requests.create!({ kind:, child_name: rider&.name || "New Child", parent_name: "Parent", submitted_at: 1.day.ago, school_rider: rider, source: "app",
                                        academic_year: f[:year], current_fare: 200 }.merge(attrs))
    end
  end

  def bus(n) = within_tenant(company) { f[:am].routes.find_by!(number: n).id }
  def move(rid, lat, lng, postal = "999999", **) = request!("adr", rid, address: "Blk 9 New Road", postal:, lat:, lng:, effective_on: "2026-11-16", **)
end
