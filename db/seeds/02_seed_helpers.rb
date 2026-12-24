# Helpers for the seed files below (loaded first by name order).
module SeedFiles
  def self.open(*path) = File.open(Rails.root.join("db/seeds/files", *path))

  # The platform's preset vehicle types (01_vehicle_types). Seeds pick from these only: a type someone added on a shared
  # server (staging) has no rate card in the seed, so booking or paying with it fails.
  def self.vehicle_types(company) = VehicleType.enabled_for(company).where(key: PRESET_TYPE_KEYS)

  PRESET_TYPE_KEYS = YAML.load_file(Rails.root.join("config/presets/vehicle_types.yml")).pluck("key").freeze
end

AFTER_SAMPLE = "seed-assigned-after-start".freeze
# Entered late, then marked Completed by the office (V7-A3; 99zr).
OFFICE_DONE_SAMPLE = "seed-office-completed".freeze

# Sample history: the past runs of the company count as driven, where the 5-minute job would mark every run with a bus that
# nobody started in the Driver app Missed (V7-A1) and the status follows the driver (V8-A2). A run with a bus gets the driver's
# Start and End at its planned times (completed_via driver); a run with no bus is kept as the clock completed it before V8-A2
# (completed_via auto). MISSED_SAMPLE stays Missed (99zq_missed_run), NOT_STARTED_SAMPLE Not Started and NO_VEHICLE_SAMPLE
# with no bus (99zzf_run_status_follows_driver).
# Seeded rows are made after their start, so their assignment stamps go back a day, or they would all show Assigned After
# Start (V7-A2); AFTER_SAMPLE keeps both (99zr_assigned_after_start_run).
MISSED_SAMPLE = "seed-missed-client-visit".freeze
NOT_STARTED_SAMPLE = "seed-not-started-today".freeze
NO_VEHICLE_SAMPLE = "seed-no-vehicle-past".freeze

def complete_past_runs(now = Time.current)
  after = Trip.where(label: [ AFTER_SAMPLE, OFFICE_DONE_SAMPLE ]).select(:id)
  past = TripOccurrence.where(date: ..now.to_date).where("trip_id IS NULL OR trip_id NOT IN (?)", after)
  %w[vehicle_assigned_at driver_assigned_at].each do |stamp|
    past.where("#{stamp} > starts_at").update_all("#{stamp} = starts_at - interval '1 day'") # rubocop:disable Rails/SkipsModelValidations
  end
  sample = Trip.where(label: [ MISSED_SAMPLE, AFTER_SAMPLE, OFFICE_DONE_SAMPLE, NOT_STARTED_SAMPLE, NO_VEHICLE_SAMPLE ]).select(:id)
  done = TripOccurrence.where(status: %w[scheduled missed], date: ..now.to_date, ends_at: ..now).where("trip_id IS NULL OR trip_id NOT IN (?)", sample)
  via = "CASE WHEN trip_occurrences.vehicle_id IS NULL THEN 'auto' ELSE 'driver' END"
  rows = done.pluck(:id, :date, :company_id, :ends_at, :status, Arel.sql(via))
             .map { |id, date, company_id, at, from, note| { id:, date:, company_id:, at:, from:, note: } }
  done.where.not(vehicle_id: nil)
      .update_all("started_at = COALESCE(started_at, starts_at), ended_at = COALESCE(ended_at, ends_at)") # rubocop:disable Rails/SkipsModelValidations
  done.update_all("status = 'completed', completed_via = #{via}") # rubocop:disable Rails/SkipsModelValidations
  Occurrences::StatusLog.bulk(rows, from: nil, to: "completed", event: "complete")
  Occurrences::Complete.call
end

def with_company(code, &)
  ActsAsTenant.with_tenant(Company.find_by!(code:), &)
end
