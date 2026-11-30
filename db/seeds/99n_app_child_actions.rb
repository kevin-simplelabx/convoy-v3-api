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
    other = am.stop.position.zero? ? 1 : 0
    mark = OccurrencePassenger.find_or_initialize_by(occurrence_id: occ.id, occurrence_date: occ.date, passenger_key: rider.rid)
    if mark.new_record?
      board = occ.starts_at || (yesterday.in_time_zone + 7.hours)
      mark.update!(company_id: occ.company_id, name: ethan.name, state: "alighted", marked_by: "Mdm Rosnah", source: "driver_app",
                   boarded_at: board, board_method: "qr", board_position: other, alighted_at: board + 40.minutes, alight_method: "qr",
                   alight_position: stops)
    end
  end
  puts "Convoy App child actions: Ethan's Ask My Parent of #{yesterday} (answered)#{"; off-point boarding on #{occ.date}" if occ}"
end
