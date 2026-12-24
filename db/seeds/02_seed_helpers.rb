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

# Sample history: the past runs of the company count as driven (completed), where the 5-minute job would mark every run with a
# bus that nobody started in the Driver app Missed (V7-A1). MISSED_SAMPLE stays Missed (99zq_missed_run).
# Seeded rows are made after their start, so their assignment stamps go back a day, or they would all show Assigned After
# Start (V7-A2); AFTER_SAMPLE keeps both (99zr_assigned_after_start_run).
MISSED_SAMPLE = "seed-missed-client-visit".freeze

def complete_past_runs(now = Time.current)
  after = Trip.where(label: [ AFTER_SAMPLE, OFFICE_DONE_SAMPLE ]).select(:id)
  past = TripOccurrence.where(date: ..now.to_date).where("trip_id IS NULL OR trip_id NOT IN (?)", after)
  %w[vehicle_assigned_at driver_assigned_at].each do |stamp|
    past.where("#{stamp} > starts_at").update_all("#{stamp} = starts_at - interval '1 day'") # rubocop:disable Rails/SkipsModelValidations
  end
  sample = Trip.where(label: [ MISSED_SAMPLE, AFTER_SAMPLE, OFFICE_DONE_SAMPLE ]).select(:id)
  TripOccurrence.where(status: %w[scheduled missed], date: ..now.to_date, ends_at: ..now)
                .where("trip_id IS NULL OR trip_id NOT IN (?)", sample)
                .update_all("status = 'completed', missed_at = NULL, completed_via = CASE WHEN ended_at IS NOT NULL THEN 'driver' ELSE 'auto' END") # rubocop:disable Rails/SkipsModelValidations
  Occurrences::Complete.call
end

def with_company(code, &)
  ActsAsTenant.with_tenant(Company.find_by!(code:), &)
end
