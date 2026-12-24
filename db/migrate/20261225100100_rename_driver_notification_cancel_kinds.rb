# V8-A3 (Q6): the Driver app's cancel / restore lines take the prototype's names. Old rows: run_cancelled → trip.cancelled,
# and the restore line (run_changed titled "Trip back on") → trip.restored. Safe to run twice.
class RenameDriverNotificationCancelKinds < ActiveRecord::Migration[8.1]
  def up
    safety_assured do # data only, on rows matched by kind
      execute "UPDATE driver_notifications SET kind = 'trip.cancelled' WHERE kind = 'run_cancelled'"
      execute "UPDATE driver_notifications SET kind = 'trip.restored' WHERE kind = 'run_changed' AND title = 'Trip back on'"
    end
  end

  def down
    safety_assured do
      execute "UPDATE driver_notifications SET kind = 'run_cancelled' WHERE kind = 'trip.cancelled'"
      execute "UPDATE driver_notifications SET kind = 'run_changed' WHERE kind = 'trip.restored'"
    end
  end
end
