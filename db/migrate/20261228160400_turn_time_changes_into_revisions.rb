# V9-R2 step 2, data: every Every Run From change (trip_time_changes) becomes a revision from its date (C5). Times stay the
# same. Safe to run twice. The empty table goes with the old trip columns (V9-R2 step 4).
class TurnTimeChangesIntoRevisions < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    Company.find_each do |company|
      ActsAsTenant.with_tenant(company) do
        Time.use_zone(company.timezone) { say "#{company.code}: #{TripRevisions::FromTimeChanges.call} revisions" }
      end
    end
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
