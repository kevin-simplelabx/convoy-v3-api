# Writes occurrence_status_changes (V8-R2): one row each time a lifecycle event changes a run's stored status. Called by
# the services that fire the event (Edit, Move, DriverProgress, DriverApp::Drive) inside their transaction, and in bulk by
# Occurrences::Complete. by = a User, a DriverAccount, another account (its name is kept) or nil (the job, the client).
module Occurrences
  module StatusLog
    module_function

    def add(occ, event:, from:, source:, by: nil, by_client: false, at: Time.current, note: nil)
      return if from == occ.status

      occ.status_changes.create!(company_id: occ.company_id, from_status: from, to_status: occ.status, event: event.to_s, source:,
                                 by_client:, at:, note:, **who(by))
    end

    # rows: [{ id:, date:, company_id:, at:, from: (optional), note: (optional) }] that went from `from` to `to` in one bulk write.
    def bulk(rows, from:, to:, event:, source: "job", note: nil)
      return if rows.empty?

      now = Time.current
      OccurrenceStatusChange.insert_all!(rows.map do |r|
        { company_id: r[:company_id], occurrence_id: r[:id], occurrence_date: r[:date], from_status: r.fetch(:from, from), to_status: to, event:, source:,
          at: r[:at], note: r.fetch(:note, note), created_at: now }
      end)
    end

    def who(by)
      case by
      when User then { by_user_id: by.id, by_name: by.name }
      when DriverAccount then { by_driver_account_id: by.id, by_name: by.name }
      when nil then {}
      else { by_name: by.try(:display_name) || by.try(:name) }
      end
    end
  end
end
