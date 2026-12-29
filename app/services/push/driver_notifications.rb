# Pushes Driver app bell lines (driver_notifications) to the phone of the driver account, whichever company the line is
# from. The data says what a tap opens: the app picks `membership` (PATCH /driver/session) when it is not the current one,
# refetches the bell and opens the line as the bell does (notifications.md § Push). A new, changed or cancelled trip, a route change and an
# Acknowledge notice play the app's "New trip or notice" sound (API-ISSUES #46). trip.cancelled / trip.restored (V8-A3) also
# carry trip_id (= the run id), at and by (who: the office user, or "Client"); never the reason or a fee.
# route.changed_now (V9-D1, a stop moved on the way) has its own sound. Times are in the driver's Time Format.
module Push
  class DriverNotifications < ApplicationService
    ALERT_KINDS = %w[run_assigned run_changed time_changed route.changed trip.cancelled trip.restored run_removed].freeze
    CANCEL_KINDS = { "trip.cancelled" => :cancelled, "trip.restored" => :back }.freeze

    def initialize(ids:)
      @ids = ids
    end

    def call
      ActsAsTenant.without_tenant do
        lines = DriverNotification.where(id: @ids, pushed_at: nil).includes(:notice, :company).to_a
        @runs = cancel_runs(lines)
        accounts = Realtime.driver_accounts(lines.map { { driver_id: it.driver_id, operator_driver_id: it.operator_driver_id } })
        account_of = ->(line) { line.driver_account_id || accounts[member_of(line)] }
        devices = DriverDevice.where(driver_account_id: lines.filter_map(&account_of).uniq).group_by(&:driver_account_id)
        formats = DriverAccount.where(id: devices.keys).pluck(:id, :time_format).to_h
        pushed = lines.select do |line|
          phones = devices[account_of.(line)] or next
          title, body = line.text(formats.fetch(account_of.(line)))
          phones.map { Push.deliver(it, title:, body:, data: data(line, member_of(line)), alert: alert(line)) }.any?
        end
        DriverNotification.where(id: pushed.map(&:id)).update_all(pushed_at: Time.current) if pushed.any? # rubocop:disable Rails/SkipsModelValidations
      end
    end

    private

    def alert(line) = line.kind == "route.changed_now" ? :route : alert?(line)
    def alert?(line) = ALERT_KINDS.include?(line.kind) || (line.kind == "notice" && line.notice&.ack?)

    # [:driver, id] / [:operator_driver, id]; nil for a line of the account itself (Welcome).
    def member_of(line)
      if line.driver_id then [ :driver, line.driver_id ] elsif line.operator_driver_id then [ :operator_driver, line.operator_driver_id ] end
    end

    def data(line, member)
      { type: "driver_notification", id: line.id, kind: line.kind, company_id: line.company_id, membership: member && "#{member[0]}-#{member[1]}",
        run_id: line.occurrence_id, run_date: line.occurrence_date&.iso8601, notice_id: line.driver_notice_id, vehicle_id: line.vehicle_id }
        .merge(cancel_data(line), change_data(line))
    end

    # Route changes (V9-D1): the first one of the line and its day (View Changes opens Plan on it). Not `from`: FCM keeps that
    # key for itself and refuses the message.
    def change_data(line)
      return {} unless line.kind.start_with?("route.changed")

      line.params["changes"].first.then { { route_change_id: it["id"], route_change_from: it["from"] } }
    end

    # { trip_id, at, by } of a trip.cancelled / trip.restored line: the run's latest cancel / restore up to the line.
    def cancel_data(line)
      what = CANCEL_KINDS[line.kind] or return {}
      run = @runs[[ line.occurrence_id, line.occurrence_date ]]
      info = run && DriverApp::Runs.cancel_info(run, what, upto: line.created_at)
      { trip_id: line.occurrence_id, at: info&.dig(:at)&.iso8601, by: info&.dig(:by) }
    end

    def cancel_runs(lines)
      keys = lines.select { CANCEL_KINDS.key?(it.kind) }.map { [ it.occurrence_id, it.occurrence_date ] }
      return {} if keys.empty?

      TripOccurrence.where([ :id, :date ] => keys).includes(:status_changes).index_by { [ it.id, it.date ] }
    end
  end
end
