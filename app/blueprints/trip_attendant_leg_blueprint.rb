# Pick Up / Drop Off Bus Attendant on a School Run (V8-D3), in the shape the trip form sends back: the attendant as saved
# on the trip (name, mobile), at stop | else, the place (PlaceBlueprint, Street View, notes, photos), time and the
# drop-off's estimate (`time_estimated`, HH:MM, when no time is entered). Convoy OS only.
class TripAttendantLegBlueprint < ApplicationBlueprint
  extend PlaceBlueprint

  fields :attendant_id, :attendant_name, :at, :position, :name, :address, :lat, :lng, :street_view_url, :note, :attendant_note
  field(:attendant_phone) { |l| PhoneNormalizer.display(l.attendant_phone) }
  field(:time) { |l| l.time_hm }
  field(:time_estimated) { |l| l.time_estimated_hm }
  place_fields(notes_split: true)
  field(:photos) { |l| l.photos.map { |p| { id: p.id, position: p.position }.merge(p.decorate.photo_info) } }
end
