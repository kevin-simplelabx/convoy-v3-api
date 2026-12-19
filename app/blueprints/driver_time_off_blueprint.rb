# A driver's time off (V5-B1). With the placement option (DriverTimeOffBlocks): blocks per date / bus, overlapping runs
# (kept or not) and to_decide.
class DriverTimeOffBlueprint < ApplicationBlueprint
  PLACED = ->(_name, _o, options) { options.key?(:placement) }

  fields :kind, :starts_on, :ends_on, :note, :files_count
  field(:group) { |o| o.group }
  field(:label) { |o| o.label }
  field(:start_time) { |o| o.span_hm.first }
  field(:end_time) { |o| o.span_hm.last }
  field(:all_day) { |o| o.all_day? }
  field(:driver) do |o|
    p = o.person
    p && { kind: o.driver_id ? "own" : "operator", id: p.id, name: p.name }
  end
  field(:by) { |o| o.created_by&.name }
  field(:at) { |o| o.created_at }

  field(:blocks, if: PLACED) { |o, options| options[:placement].by_time_off.dig(o.id, :blocks) }
  field(:overlaps, if: PLACED) { |o, options| options[:placement].by_time_off.dig(o.id, :overlaps) }
  field(:to_decide, if: PLACED) { |o, options| options[:placement].by_time_off.dig(o.id, :to_decide) }

  view :full do
    field(:files) { |o| o.files.map { { id: it.id }.merge(it.decorate.file_info(:file)) } }
  end
end
