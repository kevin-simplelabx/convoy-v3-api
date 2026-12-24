# V8-D4 (Q17): when the bus left the run's last point. The client's trip (Client Portal, Convoy App, tracking) ends
# then, while the driver's run stays open until Complete Trip (a School Run still drops off the bus attendant). Plus the
# office bell's "Left without the bus attendant" lookup (attendant pick-ups answered No).
class AddLastPointLeftAtToTripOccurrences < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_column :trip_occurrences, :last_point_left_at, :timestamptz, if_not_exists: true
    add_index :occurrence_leg_events, %i[company_id boarded_at], where: "boarded = false", name: "index_occurrence_leg_events_not_boarded",
                                                                 algorithm: :concurrently, if_not_exists: true
  end
end
