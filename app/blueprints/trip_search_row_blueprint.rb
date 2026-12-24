# One row of the Scheduler's trip search list.
class TripSearchRowBlueprint < ApplicationBlueprint
  field(:occurrence_id) { |o| o.id }
  fields :key, :date, :trip_id, :school_route_id, :kind, :title, :trip_label, :vehicle_id, :operator_id
  field(:start_time) { |o| o.start_time_hm }
  field(:end_time) { |o| o.end_time_hm }
  field(:client_name) { |o| o.client&.name }
  field(:service_for) { |o| o.trip&.service_for.presence }
  field(:sub) { |o| o.search_sub }
  field(:plate) { |o| o.vehicle&.plate }
  field(:operator_name) { |o| o.operator&.name }
  field(:driver) { |o| o.vehicle && o.driver_info }
  field(:grid_status) { |o| o.grid_status }
end
