# V9-R8: the fare offers replaced these columns; no reader is left. Refuses to run while a quote has no offer.
class DropQuoteColumnsFromBusRequests < ActiveRecord::Migration[8.1]
  def up
    left = select_value("SELECT COUNT(*) FROM bus_requests r WHERE r.quote_amount IS NOT NULL AND NOT EXISTS (SELECT 1 FROM bus_request_fare_offers o WHERE o.bus_request_id = r.id)")
    raise "#{left} quotes are not in bus_request_fare_offers yet. Run 20261228133300 first" if left.to_i.positive?

    safety_assured { remove_columns :bus_requests, :quote_amount, :quote_base, :quote_unit, :quote_note, :quoted_at, :quoted_by_id, :offer_by, :agree }
  end

  def down
    change_table :bus_requests, bulk: true do |t|
      t.decimal :quote_amount, precision: 12, scale: 2
      t.decimal :quote_base, precision: 12, scale: 2
      t.string :quote_unit
      t.text :quote_note
      t.timestamptz :quoted_at
      t.references :quoted_by, foreign_key: { to_table: :users }, index: false
      t.timestamptz :offer_by
      t.string :agree
    end
    execute(<<~SQL.squish)
      UPDATE bus_requests r SET quote_amount = o.amount, quote_base = o.base, quote_unit = o.unit, quote_note = o.note, quoted_at = o.offered_at, quoted_by_id = o.offered_by_id,
        offer_by = o.answer_by,
        agree = CASE WHEN r.kind = 'new' THEN NULL WHEN o.declined_at IS NOT NULL THEN 'no' WHEN o.accepted_at IS NOT NULL THEN 'yes' WHEN r.status = 'Accepted' THEN 'wait' END
      FROM (SELECT DISTINCT ON (bus_request_id) * FROM bus_request_fare_offers WHERE source = 'office' ORDER BY bus_request_id, id DESC) o
      WHERE o.bus_request_id = r.id
    SQL
  end
end
