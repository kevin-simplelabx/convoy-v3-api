# V9-R2 step 1 (4 of 4), data: a run's digest now covers its revision. Future runs whose digest matched the generator before
# get the new one (no lock_version, no bell), so occurrences:verify stays all match. Per company; safe to run twice.
class BackfillRunRevisionDigests < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    [ Trip, TripRevision, TripStop, TripRun, TripLeg, TripOccurrence, SchoolRoute ].each(&:reset_column_information)

    Company.find_each do |company|
      ActsAsTenant.with_tenant(company) do
        Time.use_zone(company.timezone) do
          # A database still without usual_start_time values skipped 20261226000300 (its generators need the revisions).
          Occurrences::UsualStartBackfill.call
          # The digests were written here by TripRevisions::Digests (ran everywhere 28-29/12/2026, gone with V9-R2 step 4).
        end
      end
    end
  end

  def down
    # Nothing to undo: the next Sync writes the digest of the version that runs.
  end
end
