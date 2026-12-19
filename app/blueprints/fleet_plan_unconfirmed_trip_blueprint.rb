# A Plan Unconfirmed Trip (V5-C2). `title_shown` = title, else the client, else "Unconfirmed trip"; `runs_month` = days a week x 4.33
# (no days = every day, counted as 5); `key` = its card on the board.
class FleetPlanUnconfirmedTripBlueprint < ApplicationBlueprint
  fields :title, :client_name, :client_id, :kind, :kind_name, :start_time_hm, :end_time_hm, :days, :from_text, :to_text, :seats,
         :monthly_price, :vehicle_id, :note, :lock_version, :created_at, :updated_at
  field(:key) { |p| FleetPlan::Unconfirmed.key_for(p.id) }
  field(:title_shown, &:display_title)
  field(:start_time) { |p| p[:start_time] }
  field(:end_time) { |p| p[:end_time] }
  field(:every_day, &:every_day?)
  field(:runs_month, &:runs_month)
  field(:vehicle) { |p| p.vehicle && { id: p.vehicle.id, plate: p.vehicle.plate, seats: p.vehicle.seats, archived: p.vehicle.discarded? } }
  field(:client) { |p| p.client && { id: p.client.id, name: p.client.name } }
  field(:created_by) { |p| p.created_by&.slice(:id, :name) }
end
