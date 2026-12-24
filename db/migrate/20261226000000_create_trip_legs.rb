# V8-R1: the drives before the first stop and after the last one are one kind of row. `trip_legs` (standby, bus attendant
# pick-up / drop-off; STI on `kind`, order before the stops = `position`) replaces `trip_standbys`; `occurrence_leg_events`
# (what the driver recorded on one run, keyed like every run table by occurrence_id + occurrence_date) replaces the
# `trip_occurrences.standby_*_at` columns. Data step: every standby becomes a leg (its photos follow it in `attachments`)
# and every run's standby times become a leg event. Safe to run twice; the old table and columns go in the next migration.
class CreateTripLegs < ActiveRecord::Migration[8.1]
  def up
    create_table :trip_legs, if_not_exists: true do |t|
      t.references :company, null: false, foreign_key: true
      t.references :trip, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :kind, null: false
      t.integer :position, default: 0, null: false
      t.string :at, default: "else", null: false
      # Standby: minutes before the first pick-up the bus reports.
      t.integer :minutes
      # Bus attendant: who (kept as typed when saved: deleting the attendant does not change the trip) and when.
      t.references :attendant, foreign_key: { on_delete: :nullify }, index: { where: "attendant_id IS NOT NULL" }
      t.string :attendant_name
      t.string :attendant_phone
      t.integer :time
      t.integer :time_estimated
      # PlaceFields
      t.string :name
      t.text :address
      t.decimal :lat, precision: 10, scale: 7
      t.decimal :lng, precision: 10, scale: 7
      t.string :place_name
      t.decimal :place_lat, precision: 10, scale: 7
      t.decimal :place_lng, precision: 10, scale: 7
      t.text :place_address
      t.boolean :address_by_hand, default: false, null: false
      t.string :street_view_url
      t.text :note
      t.text :attendant_note
      t.boolean :notes_split, default: false, null: false
      t.bigint :legacy_standby_id
      t.timestamps
      t.index %i[trip_id kind], unique: true
      t.check_constraint "kind IN ('standby', 'attendant_pickup', 'attendant_dropoff')", name: "trip_legs_kind"
      t.check_constraint "at IN ('stop', 'else')", name: "trip_legs_at"
    end

    create_table :occurrence_leg_events, if_not_exists: true do |t|
      t.references :company, null: false, foreign_key: true
      t.bigint :occurrence_id, null: false
      t.date :occurrence_date, null: false
      t.references :trip_leg, foreign_key: { on_delete: :nullify }, index: { where: "trip_leg_id IS NOT NULL" }
      t.string :kind, null: false
      t.timestamptz :arrived_at
      t.timestamptz :left_at
      t.timestamptz :skipped_at
      t.boolean :boarded
      t.timestamptz :boarded_at
      t.timestamps
      t.index %i[occurrence_id occurrence_date kind], unique: true, name: "index_occurrence_leg_events_on_run_and_kind"
      t.check_constraint "kind IN ('standby', 'attendant_pickup', 'attendant_dropoff')", name: "occurrence_leg_events_kind"
    end

    return unless table_exists?(:trip_standbys)

    safety_assured do
      say_with_time "trip_standbys → trip_legs (kind standby)" do
        execute <<~SQL.squish
          INSERT INTO trip_legs (company_id, trip_id, kind, position, at, minutes, name, address, lat, lng, place_name, place_lat,
                                 place_lng, place_address, address_by_hand, street_view_url, note, legacy_standby_id, created_at, updated_at)
          SELECT s.company_id, s.trip_id, 'standby', 0, CASE WHEN s.same THEN 'stop' ELSE 'else' END, s.minutes, s.location, s.address,
                 s.lat, s.lng, s.place_name, s.place_lat, s.place_lng, s.place_address, s.address_by_hand, s.street_view_url, s.note,
                 s.id, s.created_at, s.updated_at
          FROM trip_standbys s
          WHERE NOT EXISTS (SELECT 1 FROM trip_legs l WHERE l.trip_id = s.trip_id AND l.kind = 'standby')
        SQL
      end
      say_with_time "standby photos follow their leg" do
        execute <<~SQL.squish
          UPDATE attachments a SET attachable_type = 'TripLeg', attachable_id = l.id
          FROM trip_legs l
          WHERE a.attachable_type = 'TripStandby' AND l.legacy_standby_id = a.attachable_id
        SQL
      end
      say_with_time "run standby times → occurrence_leg_events" do
        execute <<~SQL.squish
          INSERT INTO occurrence_leg_events (company_id, occurrence_id, occurrence_date, trip_leg_id, kind, arrived_at, left_at,
                                             skipped_at, created_at, updated_at)
          SELECT o.company_id, o.id, o.date, l.id, 'standby', o.standby_arrived_at, o.standby_left_at, o.standby_skipped_at, now(), now()
          FROM trip_occurrences o
          LEFT JOIN trip_legs l ON l.trip_id = o.trip_id AND l.kind = 'standby'
          WHERE o.standby_arrived_at IS NOT NULL OR o.standby_left_at IS NOT NULL OR o.standby_skipped_at IS NOT NULL
          ON CONFLICT (occurrence_id, occurrence_date, kind) DO NOTHING
        SQL
      end
    end
  end

  def down
    drop_table :occurrence_leg_events
    drop_table :trip_legs
  end
end
