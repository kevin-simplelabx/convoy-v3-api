module Occurrences
  # The clock's part of a run's status, every few minutes:
  # - missed: a Scheduler run with a bus nobody started within TripOccurrence::MISSED_AFTER of its start (V7-A1);
  # - completed: the other runs that have ended and were not cancelled (started, no bus, or a School Bus route).
  class Complete < ApplicationService
    # Returns how many changed; the runs' watchers and drivers hear about it (Realtime).
    def call
      now = Time.current
      # A run starts on its date: the date bound leaves the later month partitions out.
      open = TripOccurrence.scheduled.where(date: ..(now.to_date + 1))
      missed = write(open.clock_missed(now), status: "missed", missed_at: Arel.sql(TripOccurrence::MISSED_AT_SQL))
      completed = write(open.awaiting_start(false).where(ends_at: ..now), status: "completed",
                        completed_via: Arel.sql("CASE WHEN ended_at IS NOT NULL THEN 'driver' ELSE 'auto' END"))
      Companies::Activate.call(completed.pluck(:company_id)) if completed.any?
      runs = missed + completed
      Realtime.runs_changed(runs.map { it.except(:company_id) }) if runs.any?
      runs.size
    end

    private

    COLUMNS = %i[id date driver_id operator_driver_id company_id].freeze

    # Clock-derived, so the version stays (update_all would count lock_version up by itself).
    def write(scope, **attrs)
      rows = scope.pluck(*COLUMNS).map { COLUMNS.zip(it).to_h }
      return rows if rows.empty?

      scope.update_all(**attrs, updated_at: Time.current, lock_version: Arel.sql("lock_version")) # rubocop:disable Rails/SkipsModelValidations
      rows
    end
  end
end
