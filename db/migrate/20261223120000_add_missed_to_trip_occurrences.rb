# V7-A1: a Scheduler run with a bus that the driver had not started 120 minutes after its start is Missed (Occurrences::Complete).
# No data step: runs the job completed before this stay completed.
class AddMissedToTripOccurrences < ActiveRecord::Migration[8.1]
  STATUSES = %w[scheduled cancelled completed removed skipped].freeze

  def up
    safety_assured do # not released; nullable column on the partitioned parent, constraint only widened
      add_column :trip_occurrences, :missed_at, :timestamptz
      replace_status_check(STATUSES + %w[missed])
      add_check_constraint :trip_occurrences, "status <> 'missed' OR missed_at IS NOT NULL", name: "trip_occurrences_missed_at"
    end
  end

  def down
    safety_assured do
      execute "UPDATE trip_occurrences SET status = 'completed', completed_via = 'auto' WHERE status = 'missed'"
      replace_status_check(STATUSES)
      remove_check_constraint :trip_occurrences, name: "trip_occurrences_missed_at"
      remove_column :trip_occurrences, :missed_at
    end
  end

  private

  def replace_status_check(statuses)
    remove_check_constraint :trip_occurrences, name: "trip_occurrences_status"
    add_check_constraint :trip_occurrences, "status IN (#{statuses.map { |s| "'#{s}'" }.join(', ')})", name: "trip_occurrences_status"
  end
end
