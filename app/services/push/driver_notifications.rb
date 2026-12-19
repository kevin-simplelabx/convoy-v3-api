# Pushes Driver app bell lines (driver_notifications) to the phone of the driver account, whichever company the line is
# from. The data says what a tap opens: the app picks `membership` (PATCH /driver/session) when it is not the current one,
# refetches the bell and opens the line as the bell does (notifications.md § Push). A new, changed or cancelled trip and an
# Acknowledge notice play the app's "New trip or notice" sound (API-ISSUES #46).
module Push
  class DriverNotifications < ApplicationService
    ALERT_KINDS = %w[run_assigned run_changed time_changed run_cancelled run_removed].freeze

    def initialize(ids:)
      @ids = ids
    end

    def call
      ActsAsTenant.without_tenant do
        lines = DriverNotification.where(id: @ids, pushed_at: nil).includes(:notice).to_a
        accounts = Realtime.driver_accounts(lines.map { { driver_id: it.driver_id, operator_driver_id: it.operator_driver_id } })
        account_of = ->(line) { line.driver_account_id || accounts[member_of(line)] }
        devices = DriverDevice.where(driver_account_id: lines.filter_map(&account_of).uniq).group_by(&:driver_account_id)
        pushed = lines.select do |line|
          devices.fetch(account_of.(line), []).map { Push.deliver(it, title: line.title, body: line.body, data: data(line, member_of(line)), alert: alert?(line)) }.any?
        end
        DriverNotification.where(id: pushed.map(&:id)).update_all(pushed_at: Time.current) if pushed.any? # rubocop:disable Rails/SkipsModelValidations
      end
    end

    private

    def alert?(line) = ALERT_KINDS.include?(line.kind) || (line.kind == "notice" && line.notice&.ack?)

    # [:driver, id] / [:operator_driver, id]; nil for a line of the account itself (Welcome).
    def member_of(line)
      if line.driver_id then [ :driver, line.driver_id ] elsif line.operator_driver_id then [ :operator_driver, line.operator_driver_id ] end
    end

    def data(line, member)
      { type: "driver_notification", id: line.id, kind: line.kind, company_id: line.company_id, membership: member && "#{member[0]}-#{member[1]}",
        run_id: line.occurrence_id, run_date: line.occurrence_date&.iso8601, notice_id: line.driver_notice_id, vehicle_id: line.vehicle_id }
    end
  end
end
