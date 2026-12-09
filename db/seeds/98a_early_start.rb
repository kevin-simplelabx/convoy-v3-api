# Start Trip Early sample (V3 I1 + G3): one of today's runs with a bus and a driver (not one of the sample Driver app accounts: those
# keep their runs untouched) that the driver started more than 60 min before
# Point 1 (early_min > 60), so Ops Control shows the teal "Started early" Info line, the Alert Log lists it and the bell's Trips
# section has a line. Prefers a run whose first pick-up is more than 75 min away (the Info is live now); otherwise the last run of
# today, started 75 min before its pick-up (history only). Safe to run twice: a day that already has one is left alone.
with_company("SD") do
  Time.use_zone(ActsAsTenant.current_tenant.timezone) do
    now = Time.current
    today = TripOccurrence.where(date: now.to_date).where.not(kind: "disposal").where.not(vehicle_id: nil)
                          .where(started_at: nil, ended_at: nil).where("driver_id IS NOT NULL OR operator_driver_id IS NOT NULL")
                          .where("driver_id IS NULL OR driver_id NOT IN (?)", Driver.where.not(driver_account_id: nil).select(:id))
                          .where("operator_driver_id IS NULL OR operator_driver_id NOT IN (?)", OperatorDriver.where.not(driver_account_id: nil).select(:id))
                          .where.not(status: LiveMap::NOT_DRIVEN)
    taken = DriverAppAction.where(occurrence_date: now.to_date).distinct.pluck(:occurrence_id)
    today = today.where.not(id: taken) if taken.any?

    next if TripOccurrence.where(date: now.to_date).exists?([ "early_min > ?", 60 ])

    run = today.where("starts_at > ?", now + 75.minutes).order(:starts_at).first || today.order(starts_at: :desc).first
    next unless run

    at = [ run.starts_at - 75.minutes, now - 1.minute ].min
    Occurrences::DriverProgress.call(run, :start, at:)
    OpsControl::Sync.call(now:)
  end
end
