# V9-R8, once: every quote of a bus request becomes its first fare offer, with the answer the parent gave (its time from
# the request's history). The end of an offer stays on the first invoice (due_at), where Lapsed is read from. Safe to run
# twice: only requests with no offer yet, and only while the old columns are there.
class MoveQuotesToFareOffers < ActiveRecord::Migration[8.1]
  def up
    return unless column_exists?(:bus_requests, :quote_amount)

    safety_assured do # a few hundred rows, one statement each
      execute(<<~SQL.squish)
        INSERT INTO bus_request_fare_offers (company_id, bus_request_id, source, amount, base, unit, note, from_on, offered_by_id, offered_at, answer_by,
                                             accepted_amount, accepted_at, declined_at, created_at, updated_at)
        SELECT r.company_id, r.id, 'office', r.quote_amount, r.quote_base, r.quote_unit, r.quote_note,
               CASE WHEN r.kind = 'new' THEN r.start_on ELSE r.effective_on END, r.quoted_by_id, COALESCE(r.quoted_at, r.updated_at), r.offer_by,
               CASE WHEN x.yes THEN r.quote_amount END,
               CASE WHEN x.yes THEN COALESCE((SELECT MAX(e.at) FROM bus_request_events e WHERE e.bus_request_id = r.id
                                              AND (e.text = 'Parent agreed to the new fare' OR e.text LIKE 'First invoice paid%')), r.updated_at) END,
               CASE WHEN r.agree = 'no' THEN COALESCE((SELECT MAX(e.at) FROM bus_request_events e WHERE e.bus_request_id = r.id
                                                       AND e.text = 'Parent did not agree to the new fare'), r.updated_at) END,
               now(), now()
        FROM bus_requests r
        CROSS JOIN LATERAL (SELECT r.agree = 'yes' OR (r.kind = 'new' AND r.status = 'Active') AS yes) x
        WHERE r.quote_amount IS NOT NULL AND NOT EXISTS (SELECT 1 FROM bus_request_fare_offers o WHERE o.bus_request_id = r.id)
        ORDER BY r.id
      SQL
      execute(<<~SQL.squish)
        UPDATE school_bills b SET due_at = r.offer_by, due_on = COALESCE(b.due_on, r.offer_by::date)
        FROM bus_requests r WHERE b.bus_request_id = r.id AND b.kind = 'first' AND b.due_at IS NULL AND r.offer_by IS NOT NULL
      SQL
    end
  end

  def down; end # the old columns are filled again by 20261228133400
end
