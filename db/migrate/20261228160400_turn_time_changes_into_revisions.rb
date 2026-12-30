# V9-R2 step 2, data: every Every Run From change (trip_time_changes) becomes a revision from its date (C5). Times stay the
# same. Safe to run twice. The empty table goes with the old trip columns (V9-R2 step 4).
class TurnTimeChangesIntoRevisions < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  # Ran everywhere on 28-29/12/2026; its service (TripRevisions::FromTimeChanges) went with the table (V9-R2 step 4, 20261230100000).
  def up; end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
