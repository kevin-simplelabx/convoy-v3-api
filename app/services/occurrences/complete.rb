module Occurrences
  # The clock's part of a run's status, every few minutes (lifecycle events miss / complete, logged). The status follows the
  # driver (V8-A2): the clock never completes a run.
  # - missed: a run with a bus (Scheduler run or School Bus route) nobody started within RunStatus::MISSED_AFTER of its
  #   start (V7-A1, V8-A2 Q3);
  # - completed: a run the driver ended in the app (ended_at), stored as completed_via driver.
  # A run with no bus stays unassigned, and a started run stays on the road until the driver or the office ends it.
  class Complete < ApplicationService
    # Returns how many changed; the runs' watchers and drivers hear about it (Realtime).
    def call
      now = Time.current
      # A run starts on its date: the date bound leaves the later month partitions out.
      open = TripOccurrence.scheduled.where(date: ..(now.to_date + 1))
      missed = write(open.clock_missed(now), :miss, at: RunStatus::MISSED_AT_SQL, status: "missed")
      completed = write(open.where.not(ended_at: nil), :complete, at: "trip_occurrences.ended_at", note: "'driver'", status: "completed",
                        completed_via: "driver")
      Companies::Activate.call(completed.pluck(:company_id)) if completed.any?
      runs = missed + completed
      Realtime.runs_changed(runs.map { it.except(:company_id) }) if runs.any?
      runs.size
    end

    private

    COLUMNS = %i[id date driver_id operator_driver_id company_id].freeze

    # The lifecycle's miss / complete events (from scheduled) for many runs at once, each with its status log row dated
    # when it became due (at: SQL). Clock-derived, so the version stays (update_all would count lock_version up by itself).
    def write(scope, event, at:, note: "NULL", **attrs)
      rows = scope.pluck(*COLUMNS, Arel.sql(at), Arel.sql(note)).map { (COLUMNS + %i[at note]).zip(it).to_h }
      return rows if rows.empty?

      scope.update_all(**attrs, updated_at: Time.current, lock_version: Arel.sql("lock_version")) # rubocop:disable Rails/SkipsModelValidations
      StatusLog.bulk(rows, from: "scheduled", to: attrs[:status], event: event.to_s)
      rows.map { it.except(:at, :note) }
    end
  end
end
