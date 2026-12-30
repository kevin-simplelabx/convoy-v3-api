# V9-R2 step 1 (2 of 4), data: every trip gets one revision with its values, every timing and stop a line with its own id,
# every stored trip run points at its trip's revision. Safe to run twice (only what is missing is written).
class FillTripRevisions < ActiveRecord::Migration[8.1]
  # Ran everywhere on 28-29/12/2026; its service (TripRevisions::Fill) went with the old columns (V9-R2 step 4, 20261230100000).
  def up; end

  def down
    # Nothing to undo: the tables and columns go with the migration before.
  end
end
