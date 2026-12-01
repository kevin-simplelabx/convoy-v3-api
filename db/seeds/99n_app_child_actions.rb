# Convoy App child actions (WIP D3b) + the boarding pass scan (B10) sample for Ethan Tan (signed in on his "iPhone 13" in 99l):
# - Ask My Parent yesterday ("Not feeling well"): the request, Rachel's and David's inbox alert ("To confirm, set Bus Not
#   Required…", opens Ethan's Bus Not Required page) and Ethan's "Rachel said OK" in his bell. Today's ask stays open, so Home shows Ask My Parent.
# - The last morning run of his AM route before today (school holidays: often weeks ago): Ethan scanned on at the point after
#   his own (not his stop) with the QR pass and off at school, so Trip History shows the off-point flag.
# His pass works with the Driver app's Scan on every run he rides (has_pass: true). Idempotent: rows by key / date.
rachel = AppIdentity.find_by!(kind: "mobile", value: ConvoyApp.normalize("mobile", "+65 9188 2045")).app_account
ethan = rachel.household.dependants.find_by!(name: "Ethan Tan")
ChildSession.find_by(dependant: ethan) or raise "Run 99l_app_child_login.rb first"
yesterday = Date.current - 1

with_company("SD") do
  school = School.find_by!(name: "St. Stephen's School")
  rider = FamilyRider.find_by!(dependant_id: ethan.id)
  at = yesterday.in_time_zone + 6.hours + 40.minutes

  req = ChildSkipRequest.find_or_create_by!(dependant: ethan, date: yesterday, session: "pm") do |r|
    r.assign_attributes(company: school.company, school:, rid: rider.rid, reason: "unwell", answered_at: at + 25.minutes, created_at: at)
  end
  parents = ConvoyApp::Child.parents(ethan)
  Push.pausing do
    ConvoyApp::Alerts.write(ConvoyApp::Alerts.rows_for(parents.map(&:app_account_id),
                                                       kind: "child_skip_request", title: "Ethan asked to skip the afternoon bus today",
                                                       body: "Reason: Not feeling well. To confirm, set Bus Not Required for Ethan this afternoon.",
                                                       company_id: school.company_id, dependant_id: ethan.id, target: "bus_not_required", target_id: ethan.id,
                                                       dedupe_key: "child_skip:#{req.id}",
                                                       created_at: at, read_at: at + 5.minutes))
    title = "Rachel said OK"
    body = "No afternoon bus for you today. Rachel told the bus."
    ConvoyApp::Alerts::Children.write([ { dependant_id: ethan.id, company_id: school.company_id, kind: "parent_ok", title:, body:, target: "home",
                                          dedupe_key: "parent_ok:#{req.id}", created_at: at + 25.minutes, read_at: at + 30.minutes } ])
  end

  am = SchoolRouteRider.joins(school_route: :plan).where(rid: rider.rid, school_plans: { school_id: school.id, session: "am" }).includes(:stop, :school_route).first
  occ = am && TripOccurrence.where(school_route_id: am.school_route_id, date: ...Date.current, status: "completed").order(date: :desc).first
  stops = am ? am.school_route.stops.size : 0
  if occ && stops > 1
    # Where the bus really stopped (not a skipped point): he gets on at a stop after his own (before it if his is the
    # last pick-up), off at school, at the times the bus was there; the run's counts are recounted from the records.
    points = Occurrences::Stops.detailed(occ).reject { it[:waypoint] }
    stopped = OccurrenceStopEvent.where(occurrence_id: occ.id, occurrence_date: occ.date, skipped: false).where.not(arrived_at: nil).index_by(&:position)
    school_point = points.last
    pickups = points[0..-2].select { stopped[it[:position]] } - points.select { it[:position] == am.stop.position }
    on = pickups.find { it[:position] > am.stop.position } || pickups.last
    mark = OccurrencePassenger.find_or_initialize_by(occurrence_id: occ.id, occurrence_date: occ.date, passenger_key: rider.rid)
    # A tick by the driver (95_driver_app) is left alone; this seed's own row (marked by the attendant) is written again.
    if mark.new_record? || mark.marked_by == "Mdm Rosnah"
      board, off = if on && stopped[school_point[:position]]
        [ stopped[on[:position]].arrived_at + 1.minute, stopped[school_point[:position]].arrived_at + 1.minute ]
      else # run not driven in the app: the planned times
        on ||= points.find { it[:position] != am.stop.position }
        [ occ.starts_at + 10.minutes, occ.ends_at ]
      end
      mark.update!(company_id: occ.company_id, name: ethan.name, state: "alighted", marked_by: "Mdm Rosnah", source: "driver_app",
                   boarded_at: board, board_method: "qr", board_position: on[:position], alighted_at: off, alight_method: "qr",
                   alight_position: school_point[:position])
      DriverApp::Drive.recount(occ)
    end
  end
  puts "Convoy App child actions: Ethan's Ask My Parent of #{yesterday} (answered)#{"; off-point boarding on #{occ.date}" if occ}"
end
