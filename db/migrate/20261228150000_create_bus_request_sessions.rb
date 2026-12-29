# V9-R7: what a bus request asks of each session (AM / PM) and the bus Convoy found for it, stored so the Requests list
# never asks the road service. picked_* = the bus, place in the order and stop name the office picked (V9-E2 / E3).
class CreateBusRequestSessions < ActiveRecord::Migration[8.1]
  def change
    create_table :bus_request_sessions do |t|
      t.references :company, null: false, foreign_key: true
      t.references :bus_request, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :session, null: false
      t.string :operation, null: false
      t.string :answer
      t.string :reason
      t.references :best_route, foreign_key: { to_table: :school_routes, on_delete: :nullify }
      t.string :route_label
      t.string :current_label
      t.boolean :joins_stop, null: false, default: false
      t.string :stop_name
      t.integer :place
      t.integer :stop_time
      t.integer :seats_left
      t.decimal :net_minutes, precision: 6, scale: 1
      t.decimal :cost, precision: 8, scale: 1
      t.integer :riders_changed
      t.integer :largest_change
      t.integer :straight_line_legs, null: false, default: 0
      t.references :picked_route, foreign_key: { to_table: :school_routes, on_delete: :nullify }
      t.integer :picked_place
      t.string :picked_stop_name
      t.references :plan, foreign_key: { to_table: :school_plans, on_delete: :nullify }
      t.string :plan_digest
      t.string :request_digest
      t.datetime :checked_at
      t.timestamps

      t.index %i[bus_request_id session], unique: true
      t.check_constraint "session IN ('AM', 'PM')", name: "bus_request_sessions_session"
      t.check_constraint "operation IN ('join', 'move', 'leave')", name: "bus_request_sessions_operation"
      t.check_constraint "answer IN ('same_bus', 'other_bus', 'bus_found', 'no_bus', 'seat_freed', 'not_on_route', 'no_plan', 'no_location')",
                         name: "bus_request_sessions_answer"
      t.check_constraint "reason IN ('full', 'long')", name: "bus_request_sessions_reason"
    end
  end
end
