# Convoy App Phase 4b (D1) samples for the Tan Family (Rachel), so every new screen has something to show:
# - Bus Not Required: Ethan, Pick-up only, Sick "Fever" on the 2nd and 3rd school bus days after tomorrow (set through
#   ConvoyApp::Parents::Absences, as the app does; only when Ethan has no upcoming day yet);
# - Report an Issue: one report "Bus was late" (IS-…) for Ethan's pick-up;
# - Stop Photos: an open SimpleDrive photo request for parents at Ethan's pick-up point (when the point has none open).
# School Calendar reads St. Stephen's AY 2026 / 2027 from 48_school_setup. Idempotent.
rachel = AppIdentity.find_by!(kind: "mobile", value: ConvoyApp.normalize("mobile", "+65 9188 2045")).app_account
member = HouseholdMember.active.find_by!(app_account: rachel)
household = member.household
ethan = household.dependants.find_by!(name: "Ethan Tan")
kid = ConvoyApp::Parents::RiderRequest.kids(household).find { it.dependant.id == ethan.id } or raise "Run 99d_app_school.rb first"

ConvoyApp::Parents.within(kid.company) do
  Audited.audit_class.as_user(rachel) do
    today = Date.current
    unless SchoolRiderAbsence.where(school: kid.school, rid: kid.rider.rid, date: today..).exists?
      cal = ConvoyApp::Parents::SchoolDays.new(kid.school, today, today + ConvoyApp::Parents::Absences::AHEAD)
      days = ((today + 2)..(today + ConvoyApp::Parents::Absences::AHEAD)).select { cal.bus_day?(it) }.first(3).drop(1)
      ConvoyApp::Parents::Absences.new(member).save(dependant_id: ethan.id, dates: days.map(&:iso8601), trip: "am", reason: "sick", note: "Fever") if days.any?
    end

    details = "The bus came 15 minutes after the pick-up time and Ethan was late for school."
    unless AppIssueReport.exists?(household_id: household.id, details:)
      ConvoyApp::Parents::ReportIssue.call(member:, params: { dependant_id: ethan.id, trip: "am", category: "late", details: })
    end
  end

  fr = FamilyRider.find_by!(family: kid.family, rid: kid.rider.rid)
  point = ConvoyApp::Parents::Ride.new(ethan, fr).place("am")&.dig(:stop)&.stop_point
  if point && !point.photo_requests.open.exists?
    StopPhotos.ask(point, audience: "parents", user: User.find_by(email: "ops@simpledrive.sg"), max: 6)
  end
end
