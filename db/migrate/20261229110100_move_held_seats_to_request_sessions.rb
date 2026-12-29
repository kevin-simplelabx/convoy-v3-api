# V9-E3, once: every seat held for an accepted request (bus_request_places) becomes the bus picked on its session
# (bus_request_sessions.picked_*). A new stop had no name of its own ("New stop at the child's block, after …"), so its name stays empty:
# the address names it. Safe to run twice: a session that already has a bus picked is left as it is, and nothing runs once the
# old table is gone.
class MoveHeldSeatsToRequestSessions < ActiveRecord::Migration[8.1]
  MOVE = <<~SQL.squish
    INSERT INTO bus_request_sessions (company_id, bus_request_id, session, operation, picked_route_id, picked_route_label, picked_joins_stop, picked_stop_name,
                                      picked_net_minutes, picked_at, created_at, updated_at)
    SELECT r.company_id, p.bus_request_id, p.session, 'join', p.school_route_id, COALESCE(p.route_label, sr.label), p.kind = 'fits',
           CASE WHEN p.kind = 'fits' THEN p.stop_name END, p.delta_minutes,
           COALESCE((SELECT MAX(o.offered_at) FROM bus_request_fare_offers o WHERE o.bus_request_id = r.id AND o.source = 'office'), r.updated_at), now(), now()
    FROM bus_request_places p
    JOIN bus_requests r ON r.id = p.bus_request_id
    LEFT JOIN school_routes sr ON sr.id = p.school_route_id
    ON CONFLICT (bus_request_id, session) DO UPDATE
      SET picked_route_id = EXCLUDED.picked_route_id, picked_route_label = EXCLUDED.picked_route_label, picked_joins_stop = EXCLUDED.picked_joins_stop,
          picked_stop_name = EXCLUDED.picked_stop_name, picked_net_minutes = EXCLUDED.picked_net_minutes, picked_at = EXCLUDED.picked_at, updated_at = now()
      WHERE bus_request_sessions.picked_at IS NULL
  SQL

  # Held seats whose session does not hold the same bus.
  LEFT = <<~SQL.squish
    SELECT p.bus_request_id, p.session FROM bus_request_places p
    LEFT JOIN school_routes sr ON sr.id = p.school_route_id
    LEFT JOIN bus_request_sessions s ON s.bus_request_id = p.bus_request_id AND s.session = p.session AND s.picked_at IS NOT NULL
      AND s.picked_route_id IS NOT DISTINCT FROM p.school_route_id AND s.picked_route_label IS NOT DISTINCT FROM COALESCE(p.route_label, sr.label)
      AND s.picked_joins_stop = (p.kind = 'fits') AND s.picked_net_minutes IS NOT DISTINCT FROM p.delta_minutes
      AND (p.kind <> 'fits' OR s.picked_stop_name IS NOT DISTINCT FROM p.stop_name)
    WHERE s.id IS NULL ORDER BY 1, 2
  SQL

  def up
    return unless table_exists?(:bus_request_places)

    safety_assured { execute(MOVE) } # a few hundred rows, one statement
  end

  def down; end # the old table is filled again by 20261229110200
end
