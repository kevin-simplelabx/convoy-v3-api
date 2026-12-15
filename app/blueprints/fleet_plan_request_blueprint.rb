# A Plan change waiting for (or given) approval (V4-F3). can_decide: the viewer may Approve / Decline it now (option `user`).
class FleetPlanRequestBlueprint < ApplicationBlueprint
  KIND_LABELS = { "sb" => "School Bus admin", "mgr" => "Manager" }.freeze

  fields :item_key, :trip_id, :school_route_id, :title, :kind, :effective_from, :pay_amount, :pay_basis, :status, :decided_at, :note, :created_at
  field(:kind_label) { |r| KIND_LABELS[r.kind] }
  field(:draft) { |r| r.draft.slice(:id, :name) }
  field(:from_vehicle) { |r| r.from_vehicle&.slice(:id, :plate) }
  field(:to_vehicle) { |r| r.to_vehicle&.slice(:id, :plate) }
  field(:created_by) { |r| r.created_by&.slice(:id, :name) }
  field(:decided_by) { |r| r.decided_by&.slice(:id, :name) }
  field(:can_decide) { |r, o| r.pending? && FleetPlanRequestPolicy.new(o[:user], r).approve? }
end
