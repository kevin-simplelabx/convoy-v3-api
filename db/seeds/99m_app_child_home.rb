# Convoy App child mode (WIP D3a) sample for Ethan Tan, signed in on his "iPhone 13" in 99l: his bell has the St. Stephen's
# Early Dismissal notice (99h), yesterday's "bus is 8 min away" (read) and this morning's "running 5 min late". Home, My
# Stops and Account are read live from his AM 1 / PM routes, the Bus Bay (52a) and the Family; the replacement on AM 1 next
# week (45) becomes his Coming up / change today on its own (AppAlertsJob). Both notification switches stay on; no push token
# (the phone registers one). Idempotent: rows by dedupe key; switches only set when off.
rachel = AppIdentity.find_by!(kind: "mobile", value: ConvoyApp.normalize("mobile", "+65 9188 2045")).app_account
ethan = rachel.household.dependants.find_by!(name: "Ethan Tan")
session = ChildSession.find_by(dependant: ethan) or raise "Run 99l_app_child_login.rb first"
session.update!(notify_near: true, notify_changes: true) unless session.notify_near && session.notify_changes

with_company("SD") do
  school = School.find_by!(name: "St. Stephen's School")
  rider = FamilyRider.find_by!(dependant_id: ethan.id)
  am = SchoolRouteRider.joins(school_route: :plan).where(rid: rider.rid, school_plans: { school_id: school.id, session: "am" }).includes(:stop, :school_route).first
  notice = Notice.where(school:).to_audience("kids").order(:id).last
  rows = []
  if notice
    rows << { kind: "notice", title: "Notice from #{school.company.name}", body: notice.message, notice_id: notice.id, target: "home",
              created_at: notice.created_at, dedupe_key: "notice:#{notice.id}" }
  end
  if am
    label = am.school_route.label
    yesterday = Date.current - 1
    rows << { kind: "near", title: "Your bus is 8 min away", body: "Get ready at #{am.stop.name}. Look for Route #{label}.", target: "watch_live",
              created_at: yesterday.in_time_zone + 6.hours + 50.minutes, read_at: yesterday.in_time_zone + 7.hours, dedupe_key: "seed:near:#{yesterday}" }
    rows << { kind: "late", title: "Your bus is running 5 min late", body: "New pick-up time about #{ConvoyApp::Child.hm(am.stop.scheduled_time.to_i + 5)}.", target: "home",
              created_at: [ Time.current.beginning_of_day + 6.hours + 45.minutes, Time.current ].min, dedupe_key: "seed:late:#{Date.current}" }
  end
  Push.pausing do
    ConvoyApp::Alerts::Children.write(rows.map { { company_id: school.company_id, read_at: nil, **it, dependant_id: ethan.id } })
  end
end
puts "Convoy App child mode: Ethan's bell has #{ChildNotification.kept.where(dependant: ethan).count} notifications"
