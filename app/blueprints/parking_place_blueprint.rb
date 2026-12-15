# A driver parking place or a bus depot (history entry). Pass ends: { id => date } (the day before the next entry starts) and
# today: the date "current" is judged on.
class ParkingPlaceBlueprint < ApplicationBlueprint
  fields :address, :lat, :lng, :starts_on, :created_at
  field(:pinned) { |p| p.pinned? }
  field(:ends_on) { |p, options| options[:ends]&.dig(p.id) }
  field(:created_by) { |p| p.created_by && { id: p.created_by.id, name: p.created_by.shown_name } }
  # current: in use today; upcoming: starts after today; past: replaced by a later entry
  field(:status) do |p, options|
    today = options[:today]
    p.starts_on > today ? "upcoming" : (options[:ends]&.dig(p.id).nil? || options[:ends][p.id] >= today ? "current" : "past")
  end
end
