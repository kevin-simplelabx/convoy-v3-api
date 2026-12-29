# V9-E4: a change of address that moves the morning or the afternoon only (a 2-way rider): the place of the session that
# does not move, needed for the fare of two places. Filled once for the moves already sent, from the rider (still at the
# old address) or the postal codes looked up before. Safe to run twice: only rows without a stay place.
class AddStayPlaceToBusRequests < ActiveRecord::Migration[8.1]
  def up
    add_column :bus_requests, :stay_address, :string
    add_column :bus_requests, :stay_postal, :string
    add_column :bus_requests, :stay_lat, :decimal, precision: 10, scale: 7
    add_column :bus_requests, :stay_lng, :decimal, precision: 10, scale: 7
    safety_assured { execute(<<~SQL.squish) } # a few rows, one statement
      UPDATE bus_requests r
      SET stay_address = COALESCE(r.old_address, x.address), stay_postal = x.stay_postal, stay_lat = x.stay_lat, stay_lng = x.stay_lng
      FROM (
        SELECT q.id, s.address, COALESCE(q.old_postal, s.postal) AS stay_postal,
               CASE WHEN q.rider_patched_on IS NULL AND COALESCE(q.old_postal, s.postal) = s.postal THEN s.lat ELSE g.lat END AS stay_lat,
               CASE WHEN q.rider_patched_on IS NULL AND COALESCE(q.old_postal, s.postal) = s.postal THEN s.lng ELSE g.lng END AS stay_lng
        FROM bus_requests q
        JOIN school_riders s ON s.id = q.school_rider_id
        LEFT JOIN postal_geocodes g ON g.country = 'SG' AND g.postal = q.old_postal AND g.found
        WHERE q.kind = 'adr' AND q.am <> q.pm AND s.am AND s.pm AND q.stay_postal IS NULL
      ) x
      WHERE x.id = r.id
    SQL
  end

  def down
    remove_columns :bus_requests, :stay_address, :stay_postal, :stay_lat, :stay_lng
  end
end
