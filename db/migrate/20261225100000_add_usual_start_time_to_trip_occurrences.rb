# V8-R6: the run's usual start (minutes) = the trip / timetable / route time with its Every Run From changes, before the
# calendar's Changed Times / Early / Late and This Date Only. Written by the generators (in the Row, so Sync keeps it right).
# Data: Occurrences::UsualStartBackfill per company (past and future runs; future digests that matched get the new one,
# so occurrences:verify stays all match). Safe to run twice (only rows still null). Null only on runs made before it.
class AddUsualStartTimeToTripOccurrences < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    add_column :trip_occurrences, :usual_start_time, :integer unless column_exists?(:trip_occurrences, :usual_start_time)
    TripOccurrence.reset_column_information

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
    remove_column :trip_occurrences, :usual_start_time
  end
end
