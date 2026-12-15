# A saved plan version (Version History row). items_count / drivers_count come from FleetPlanVersion.with_counts (a list) or are counted.
class FleetPlanVersionBlueprint < ApplicationBlueprint
  fields :name, :date, :auto, :created_at
  field(:created_by) { |v| v.created_by&.slice(:id, :name) }
  field(:draft) { |v| v.draft&.slice(:id, :name) }
  field(:items_count) { |v| v.has_attribute?(:items_count) ? v.items_count : v.items.size }
  field(:drivers_count) { |v| v.has_attribute?(:drivers_count) ? v.drivers_count : v.drivers.size }
end
