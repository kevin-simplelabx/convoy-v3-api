# E12: an action alert nobody acknowledged in ESCALATE_AFTER minutes is emailed to the company's managers: the owner,
# Admins and users with the Operations Manager permissions (role preset "opsmgr"), active only.
module OpsControl
  module Escalation
    NAMES = { "login" => "Driver not logged in", "start" => "Trip not started", "eta" => "Running late to first pick-up",
              "miss" => "Not at first pick-up", "late" => "Late at first pick-up", "gps" => "No GPS", "gps_off" => "Started without GPS",
              "early" => "Started early" }.freeze
    SEVERITY = { 2 => "high", 1 => "medium", 0 => "low" }.freeze

    module_function

    def managers(company)
      User.kept.where(company:, status: "active").select { it.owner? || it.admin? || it.role_preset&.dig(:id) == "opsmgr" }
    end

    # Queues the emails once the surrounding transaction commits.
    def later(alert_ids)
      company = ActsAsTenant.current_tenant
      ActiveRecord.after_all_transactions_commit do
        users = managers(company)
        OpsAlert.where(id: alert_ids).find_each { |a| users.each { OpsMailer.escalation(a, it).deliver_later } }
      end
    end
  end
end
