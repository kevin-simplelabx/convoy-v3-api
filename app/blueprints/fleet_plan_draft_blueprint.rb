# A Plan draft (V4-F3). moves_count / drivers_count = the draft's stored moves and driver changes (the board and Compare give the
# changes against Live now); pending_requests_count = its changes waiting for approval. Counts come from FleetPlanDraft.with_counts.
class FleetPlanDraftBlueprint < ApplicationBlueprint
  fields :name, :effective_from, :note, :status, :lock_version, :applied_at, :created_at, :updated_at
  field(:created_by) { |d| d.created_by&.slice(:id, :name) }
  field(:applied_by) { |d| d.applied_by&.slice(:id, :name) }
  field(:moves_count) { |d| d.has_attribute?(:moves_count) ? d.moves_count : d.items.where(moved: true).count }
  field(:drivers_count) { |d| d.has_attribute?(:drivers_count) ? d.drivers_count : d.drivers.count }
  field(:pending_requests_count) { |d| d.has_attribute?(:pending_requests_count) ? d.pending_requests_count : d.requests.pending.count }
end
