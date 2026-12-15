# V4-D3: the Dry Runs page remembers that "Use These Times" / "Use This Drive Time" was applied to the original trip.
class AddTimesUsedAtToTripDryRuns < ActiveRecord::Migration[8.1]
  def change
    add_column :trip_dry_runs, :times_used_at, :datetime
  end
end
