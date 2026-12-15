# V4-C4: a School Bus route run moved for one date (This Date Only): the next AM route run on a bus, 15 minutes earlier
# (an early start for a school event). Its stops move with it in the Scheduler and the Driver app; the route plan keeps
# its times. Safe to run twice (skipped while a route run already has a shift).
with_company("SD") do
  admin = User.find_by!(email: "ops@simpledrive.sg")
  runs = TripOccurrence.where.not(school_route_id: nil)

  unless runs.where.not(shift_minutes: 0).exists?
    run = runs.visible.scheduled.where(part: 1, replacement_id: nil, started_at: nil).where.not(vehicle_id: nil)
              .where(starts_at: (Time.current + 1.day)..).joins(school_route: :plan).merge(SchoolPlan.where(session: "am"))
              .order(:starts_at).first
    Occurrences::Edit.new(run, admin).shift_today!(Clock.hm(run.start_time - 15)) if run
  end
end
