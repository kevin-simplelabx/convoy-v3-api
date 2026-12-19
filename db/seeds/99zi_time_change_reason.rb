# V5-A2: a School Bus run moved for one date with the why: St. Stephen's PM 2 (Ah Beng, PE1290S) on the next school day
# leaves 45 minutes early ("Early dismissal for Sports Day", the school's letter attached). The driver sees the amber Time
# changed chip and banner in the Driver app and has the "Time changed" bell line. Safe to run twice (skipped once a run has the note).
with_company("SD") do
  admin = User.find_by!(email: "ops@simpledrive.sg")
  note = "Early dismissal for Sports Day"
  pm2 = SchoolRoute.joins(plan: :school).merge(SchoolPlan.where(session: "pm", in_use: true)).find_by(schools: { name: "St. Stephen's School" }, number: 2)
  next if pm2.nil? || OccurrenceTimeChange.where(note:).exists?

  run = TripOccurrence.visible.scheduled.where(school_route: pm2, part: 1, replacement_id: nil, started_at: nil, shift_minutes: 0)
                      .where.not(vehicle_id: nil).where.not(driver_id: nil).where(date: (Date.current + 1)..).order(:starts_at).first
  next unless run

  edit = Occurrences::Edit.new(run, admin)
  edit.shift_today!(Clock.hm(run.start_time - 45), note:)
  edit.add_time_file!(SeedFiles.open("scheduler", "sports-day-early-dismissal.pdf"))
end
