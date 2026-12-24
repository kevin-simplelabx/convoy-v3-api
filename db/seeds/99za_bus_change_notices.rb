# V4-E1: Bus Change Notices for SimpleDrive, one of each status, on runs of recurring trips (the runs are left as they are: each
# notice says the run came from another bus to the bus it is on now, so a pending one is still valid when the job looks at it):
#   pending   the next shuttle run 2–6 hours ahead (orange edge, Keep Pending) + From This Date On 2–5 days ahead, Send Later
#             tomorrow 10:00 (a School Run when one runs then: driver, parents, client; else a shuttle)
#   sent      a shuttle run tomorrow, sent by ops@ (Send Now)
#   auto      a shuttle run earlier today, sent by Convoy (in the bell under Sent automatically)
#   not_sent  a run 3–6 days ahead, Don't Send by ops@
# Rows are written directly (nobody is told). Safe to run twice (skipped while the company has any notice).
with_company("SD") do
  next if BusChangeNotice.exists?

  admin = User.find_by!(email: "ops@simpledrive.sg")
  company = Company.find_by!(code: "SD")
  now = Time.current
  runs = TripOccurrence.where(status: %w[scheduled completed]).joins(:trip).merge(Trip.kept.where.not(kind: "dry_run").where("cardinality(trips.days) > 0"))
                       .where(part: 1, replacement_id: nil).where.not(vehicle_id: nil).includes(:trip, :vehicle).order(:starts_at)
  others = Vehicle.kept.order(:plate).to_a
  used = []

  pick = lambda do |range, kind: "corporate_shuttle"|
    run = runs.where(starts_at: range, trips: { kind: }).where.not(id: used).first
    used << run.id if run
    run
  end

  add = lambda do |run, status, scope: "one", decided_by: nil, sent_at: nil, send_at: nil|
    next unless run

    from = others.find { it.id != run.vehicle_id }
    trip = run.trip
    BusChangeNotice.create!(
      source: "scheduler", trip:, scope:, occurrence_ids: [ run.id ], occurrence_date: run.date, first_run_at: run.starts_at,
      effective_from: run.date, from_vehicle: from, to_vehicle: run.vehicle, audience: BusChangeNotices.audience(trip:), title: trip.title,
      message: BusChangeNotices.message(company:, title: trip.title, scope:, date: run.date, start_time: run.start_time, from_plate: from&.plate, to_plate: run.vehicle.plate),
      status:, send_at:, created_by: admin, decided_by:, decided_at: status == "pending" ? nil : (sent_at || now - 2.hours), sent_at:,
      drivers_told: BusChangeNotice::SENT.include?(status) ? 1 : 0, created_at: now - 3.hours
    )
  end

  add.(pick.((now + 2.hours)..(now + 6.hours)) || pick.((now + 2.hours)..(now + 2.days)), "pending")
  add.(pick.((now + 2.days)..(now + 5.days), kind: "school_run") || pick.((now + 2.days)..(now + 5.days)), "pending", scope: "later",
       send_at: (now + 1.day).change(hour: 10))
  add.(pick.((now + 1.day).beginning_of_day..(now + 1.day).end_of_day), "sent", decided_by: admin, sent_at: now - 2.hours)
  add.(pick.(now.beginning_of_day..now), "auto", sent_at: now - 30.minutes)
  add.(pick.((now + 3.days)..(now + 6.days), kind: %w[corporate_shuttle school_run ad_hoc]), "not_sent", decided_by: admin)
end
