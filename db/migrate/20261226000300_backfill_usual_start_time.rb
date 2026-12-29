# V8-R6 data step, moved here from 20261225100000 (staging deploy 25/12 failed there: the generators load Trip, whose
# `direction` enum and legs only exist after the later V8 migrations). Must stay after every V8 schema change.
# Occurrences::UsualStartBackfill per company (past and future runs; future digests that matched get the new one, so
# occurrences:verify stays all match). Safe to run twice (only rows still null).
class BackfillUsualStartTime < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    # V9-R2: the generators read trip_revisions; a database that has none yet does this in 20261228160300.
    return say("later, in 20261228160300") unless table_exists?(:trip_revisions)

    [ Trip, TripOccurrence, SchoolRoute ].each(&:reset_column_information)

    Company.find_each do |company|
      ActsAsTenant.with_tenant(company) do
        Time.use_zone(company.timezone) do
          result = Occurrences::UsualStartBackfill.call
          say "#{company.code}: #{result[:generated]} runs from the generators, #{result[:fallback]} from start_time - shift_minutes"
        end
      end
    end
  end

  def down
    # Nothing to undo: 20261225100000's down drops the column.
  end
end
