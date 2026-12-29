# V9-E3: the seats held are on bus_request_sessions now; no reader of bus_request_places is left. Locks the table and refuses to
# drop it while a seat in it is not on its session with the same bus.
require Rails.root.join("db/migrate/20261229110100_move_held_seats_to_request_sessions")

class DropBusRequestPlaces < ActiveRecord::Migration[8.1]
  BACK = <<~SQL.squish
    INSERT INTO bus_request_places (bus_request_id, session, school_route_id, route_label, kind, stop_name, delta_minutes)
    SELECT s.bus_request_id, s.session, s.picked_route_id, s.picked_route_label, CASE WHEN s.picked_joins_stop THEN 'fits' ELSE 'new' END,
           s.picked_stop_name, s.picked_net_minutes
    FROM bus_request_sessions s JOIN bus_requests r ON r.id = s.bus_request_id
    WHERE s.picked_at IS NOT NULL AND s.operation = 'join' AND r.kind = 'new'
  SQL

  def up
    return unless table_exists?(:bus_request_places)

    safety_assured { execute("LOCK TABLE bus_request_places IN ACCESS EXCLUSIVE MODE") }
    left = select_rows(MoveHeldSeatsToRequestSessions::LEFT)
    if left.any?
      raise "#{left.size} held seats are not on their request session (request, session): #{left.first(20).map { it.join(' ') }.join(', ')}. " \
            "Run 20261229110100 again (bin/rails db:migrate:redo VERSION=20261229110100), or check these requests"
    end

    drop_table :bus_request_places
  end

  def down
    create_table :bus_request_places do |t|
      t.references :bus_request, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :session, null: false
      t.references :school_route, foreign_key: { on_delete: :nullify }
      t.string :route_label
      t.string :kind, null: false
      t.string :stop_name
      t.decimal :delta_minutes, precision: 5, scale: 1
      t.index %i[bus_request_id session], unique: true
    end
    safety_assured { execute(BACK) }
  end
end
