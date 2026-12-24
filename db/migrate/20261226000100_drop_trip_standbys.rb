# V8-R1, second step: the standby lives in trip_legs and its run times in occurrence_leg_events (previous migration), so
# trip_standbys and the trip_occurrences.standby_*_at columns go. Stops when a standby or a run time was not copied.
# Irreversible (rehearse on a copy of the production DB first).
class DropTripStandbys < ActiveRecord::Migration[8.1]
  def up
    if table_exists?(:trip_standbys)
      missing = select_value(<<~SQL.squish).to_i
        SELECT count(*) FROM trip_standbys s WHERE NOT EXISTS (SELECT 1 FROM trip_legs l WHERE l.trip_id = s.trip_id AND l.kind = 'standby')
      SQL
      raise "#{missing} standby areas were not copied to trip_legs" if missing.positive?

      orphan = select_value("SELECT count(*) FROM attachments WHERE attachable_type = 'TripStandby'").to_i
      raise "#{orphan} standby photos still point at trip_standbys" if orphan.positive?
    end
    if column_exists?(:trip_occurrences, :standby_arrived_at)
      lost = select_value(<<~SQL.squish).to_i
        SELECT count(*) FROM trip_occurrences o
        WHERE (o.standby_arrived_at IS NOT NULL OR o.standby_left_at IS NOT NULL OR o.standby_skipped_at IS NOT NULL)
          AND NOT EXISTS (SELECT 1 FROM occurrence_leg_events e WHERE e.occurrence_id = o.id AND e.occurrence_date = o.date AND e.kind = 'standby')
      SQL
      raise "#{lost} runs' standby times were not copied to occurrence_leg_events" if lost.positive?
    end

    safety_assured do
      drop_table :trip_standbys, if_exists: true
      remove_column :trip_occurrences, :standby_arrived_at, if_exists: true
      remove_column :trip_occurrences, :standby_left_at, if_exists: true
      remove_column :trip_occurrences, :standby_skipped_at, if_exists: true
      remove_column :trip_legs, :legacy_standby_id, if_exists: true
    end
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
