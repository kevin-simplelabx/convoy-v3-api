# V8-A4: shuttle times changed for one day only (Convoy App). Rachel Tan (rachel.tan@google.com, 99f) rides the MBC Campus
# Shuttle (usual 07:45 morning, pinned) and now also pins the Cross-site Shuttle. On the next day both run (tomorrow when it is a
# run day), ops@simpledrive.sg moves, for That Date Only:
# - MBC Campus Shuttle: both evening runs (17:30, 18:15, both buses) 2 hours earlier -> "Evening buses leave 2 hours earlier";
# - Cross-site Shuttle: the 12:00 return run to 12:30 -> "The 12:00 bus leaves at 12:30" (a pinned route: alerted too).
# The route list card shows "Tomorrow: ...", the route page the banner (day.time_changes) and each timing its usual time; the
# alert job writes "Shuttle times change tomorrow" from 12:00 the day before (or at once when the seed runs later).
# Safe to run twice (a run already moved is left alone; on another day the next run day is moved).
work = AppIdentity.find_by!(kind: "email", value: "rachel.tan@google.com")
account = work.app_account
rider = ActsAsTenant.without_tenant { ClientRider.find_by!(app_account_id: account.id, company: Company.find_by!(code: "SD")) }
employer = ConvoyApp::Shuttles.employer!(account, rider.id)

with_company("SD") do
  Time.use_zone(ActsAsTenant.current_tenant.timezone) do
    admin = User.find_by!(email: "ops@simpledrive.sg")
    mbc = Trip.kept.find_by!(label: "seed-mbc-shuttle")
    cross = Trip.kept.find_by!(label: "seed-cross-site")
    ConvoyApp::Shuttles::Marks.pin(account:, employer:, trip_id: cross.id, pinned: true)

    evening = mbc.runs.select { it.direction == 2 }
    cross_run = cross.runs.find { it.direction == 2 && it.start_time == Clock.minutes("12:00") }
    rows = TripOccurrence.visible.where(trip_run_id: evening.map(&:line_id) + [ cross_run.line_id ], date: (Time.zone.today + 1)..(Time.zone.today + 14)).to_a
    date = rows.group_by(&:date).sort.find { |_, list| list.map(&:trip_id).uniq.size == 2 && list.none?(&:cancelled?) && list.none?(&:started_at) }&.first

    if date
      rows.select { it.date == date }.each do |occ|
        next unless occ.shift_minutes.zero?

        to = occ.trip_id == mbc.id ? occ.start_time - 120 : occ.start_time + 30
        Occurrences::Edit.new(occ, admin).shift_today!(Clock.hm(to))
      end
    end
  end
end

ConvoyApp::Shuttles::Alerts.call
