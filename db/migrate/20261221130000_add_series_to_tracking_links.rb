# V6-D1 School Run Parent Tracking Link: one link for every run of a trip × slot (scope series), turned off by the office.
# A series link has no run date, snapshot or fixed expiry (valid until the trip's end, worked out on read) and keeps the
# road line it shows (route_line, redone when the stop points change: route_line_digest).
class AddSeriesToTrackingLinks < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_column :tracking_links, :scope, :string, default: "run", null: false
    add_column :tracking_links, :turned_off_at, :timestamptz
    add_column :tracking_links, :route_line, :text
    add_column :tracking_links, :route_line_digest, :string
    change_column_null :tracking_links, :run_date, true
    change_column_null :tracking_links, :expires_at, true
    change_column_null :tracking_links, :snapshot, true
    add_check_constraint :tracking_links,
                         "scope IN ('run', 'series') AND (scope = 'series' OR (run_date IS NOT NULL AND expires_at IS NOT NULL AND snapshot IS NOT NULL))",
                         name: "tracking_links_scope_check", validate: false
    add_index :tracking_links, %i[trip_id trip_run_id slot_no], unique: true, nulls_not_distinct: true, algorithm: :concurrently,
              where: "scope = 'series' AND turned_off_at IS NULL", name: "index_tracking_links_one_series"
  end
end
