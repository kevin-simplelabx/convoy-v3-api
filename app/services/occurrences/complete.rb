module Occurrences
  # Runs that have ended and were not cancelled are completed (driver pay, invoices and reports count them).
  class Complete < ApplicationService
    # Returns how many; the runs' watchers and drivers hear about it (Realtime).
    def call
      scope = TripOccurrence.scheduled.where(ends_at: ..Time.current)
      rows = scope.pluck(:id, :date, :driver_id, :operator_driver_id, :company_id)
      runs = rows.map { |id, date, d, o, _| { id:, date:, driver_id: d, operator_driver_id: o } }
      return 0 if runs.empty?

      # Clock-derived, so the version stays (update_all would count lock_version up by itself).
      count = scope.update_all(status: "completed", updated_at: Time.current, lock_version: Arel.sql("lock_version")) # rubocop:disable Rails/SkipsModelValidations
      Companies::Activate.call(rows.map(&:last))
      Realtime.runs_changed(runs)
      count
    end
  end
end
