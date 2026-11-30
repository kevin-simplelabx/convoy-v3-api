# Daily: removes Convoy Driver accounts 30 days after Delete Account (the driver did not sign in again). Company records
# stay with the companies.
class DriverAccountsPurgeJob < ApplicationJob
  queue_as :default

  # Re-checks each one under its lock: a driver who signs in while the job runs is kept.
  def perform
    DriverAccount.due_for_deletion.find_each do |account|
      account.with_lock { DriverApp::PurgeAccount.call(account:) if DriverAccount.due_for_deletion.exists?(account.id) }
    end
  end
end
