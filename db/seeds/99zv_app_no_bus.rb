# Convoy App with no bus (V7-N1): Daniel Lim's Lim Family (99j) gets two children on St. Stephen's rider list to try the
# screens without a bus:
#   Dylan Lim  only a ride home (afternoon service, first stop of the PM route): no Track Bus, no morning card on Home
#   Emma Lim   both ways, not on any route yet: "Not on a route yet" on both legs, "no morning route yet" on Home
# Idempotent.
daniel = AppIdentity.find_by!(kind: "mobile", value: ConvoyApp.normalize("mobile", "+65 9122 6688")).app_account
household = daniel.household or raise "Run 99j_school_checks.rb first"

with_company("SD") do
  school = School.find_by!(name: "St. Stephen's School")
  family = school.families.find_by(household_id: household.id) ||
           school.families.create!(household:, code: Family.next_code(school), name: "LIM Family", name_mode: "custom", sample: true)

  [ [ "Dylan Lim", "ZZ-NB1", Date.new(2017, 4, 11), "boy", false ],
    [ "Emma Lim", "ZZ-NB2", Date.new(2018, 9, 6), "girl", true ] ].each do |name, rid, born, gender, am|
    child = household.dependants.find_or_create_by!(name:) do |d|
      d.assign_attributes(birth_date: born, gender:, level: "Primary 3", school_name: school.name, directory_school: DirectorySchool.listed(school.name))
    end
    rider = school.riders.find_or_create_by!(rid:) do |r|
      r.assign_attributes(name:, grade: "P3", postal: household.postal, am:, pm: true, source: "manual", starts_on: Date.current.beginning_of_month)
    end
    FamilyRider.find_or_create_by!(family:, school:, rid: rider.rid) { it.dependant = child }

    next if am

    plan = school.plans.where(session: "pm", in_use: true).order(:effective_from).last
    route = plan&.routes&.order(:number)&.first
    stop = route&.stops&.order(:position)&.first
    next unless stop

    SchoolRouteRider.find_or_create_by!(school_route: route, stop:, rid: rider.rid)
    stop.update!(riders_count: stop.riders.count)
    route.recount!
    plan.update!(summary: Plans.summary(plan.reload, plan.unassigned)) if plan.summary
    Occurrences::Sync.call(routes: [ route.id ], from: Date.current) # a run's pax is its route's riders_count
  end

  puts "Convoy App with no bus: #{household.name} (Dylan rides home only, Emma not on a route yet)"
end
