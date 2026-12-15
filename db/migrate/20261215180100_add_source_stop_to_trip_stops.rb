# V4-D1: a dry run's stop remembers the trip stop it was copied from (Missing photos asks at stops whose source has none;
# the Dry Runs page's "use" actions write back to it, V4-D3). Nullified when the source stop goes.
class AddSourceStopToTripStops < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_reference :trip_stops, :source_stop, index: { algorithm: :concurrently },
                                             foreign_key: { to_table: :trip_stops, on_delete: :nullify, validate: false }
  end
end
