# V9-E2 / E3: the bus the office picked for a session is the seat held (bus_request_places goes into it, 110100 / 110200); when to
# tell the drivers and the other parents, kept until the parent agrees or pays; the route changes a request made.
class AddPickedBusAndTellToBusRequests < ActiveRecord::Migration[8.1]
  def change
    add_column :bus_request_sessions, :picked_route_label, :string
    add_column :bus_request_sessions, :picked_joins_stop, :boolean
    add_column :bus_request_sessions, :picked_net_minutes, :decimal, precision: 6, scale: 1
    add_column :bus_request_sessions, :picked_at, :datetime

    add_column :bus_requests, :tell_driver_mode, :string
    add_column :bus_requests, :tell_driver_at, :datetime
    add_column :bus_requests, :tell_others_mode, :string
    add_column :bus_requests, :tell_others_at, :datetime

    create_table :bus_request_route_changes, id: false do |t|
      t.references :bus_request, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :route_change, null: false, foreign_key: { on_delete: :cascade }
      t.index %i[bus_request_id route_change_id], unique: true, name: "index_bus_request_route_changes_unique"
    end
  end
end
