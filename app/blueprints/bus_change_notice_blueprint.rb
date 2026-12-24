class BusChangeNoticeBlueprint < ApplicationBlueprint
  fields :source, :status, :closed_reason, :trip_id, :school_route_id, :fleet_plan_draft_id, :scope, :effective_from, :first_run_at,
         :occurrence_ids, :occurrence_date, :audience, :audience_text, :title, :message, :decided_at, :sent_at, :drivers_told, :accounts_told,
         :created_at, :send_at, :auto_send_at, :decided_by_name
  field(:trip_kind) { |n| n.trip&.kind }
  field(:from_vehicle) { |n| n.from_vehicle&.slice(:id, :plate) }
  field(:to_vehicle) { |n| n.to_vehicle&.slice(:id, :plate) }
  field(:created_by) { |n| n.created_by&.slice(:id, :name) }
  field(:decided_by) { |n| n.decided_by&.slice(:id, :name) }
  field(:minutes_left) { |n| n.minutes_left }
  field(:urgent) { |n| n.urgent }
  field(:can_send) { |n| n.can_send }
  field(:send_later_default) { |n| n.send_later_default }
end
