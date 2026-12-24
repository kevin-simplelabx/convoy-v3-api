# A bus attendant's usual pick-up / drop-off point (V8-D1): the shared place JSON (PlaceBlueprint), Street View ('' |
# 'none' | a link), one note for the driver and the attendant or one each (notes_split), photos (≤ 3).
class AttendantPlaceBlueprint < ApplicationBlueprint
  extend PlaceBlueprint

  fields :role, :name, :address, :lat, :lng, :street_view_url, :note, :attendant_note
  place_fields(notes_split: true)
  field(:photos) { |p| p.photos.map { |ph| { id: ph.id, position: ph.position }.merge(ph.decorate.photo_info) } }
end
