# The shared JSON of a place (V8-R3, PlaceFields): `place {name, lat, lng, address}` (the place picked, for Reset Pin;
# null = none), `address_by_hand`, and `notes_split` where the place has two notes. Blueprints `extend` it and call
# `place_fields`; hash-built payloads merge `PlaceBlueprint.json(record)`.
module PlaceBlueprint
  def self.json(record)
    h = { place: record.place, address_by_hand: record.address_by_hand }
    record.class.two_notes? ? h.merge(notes_split: record.notes_split) : h
  end

  def place_fields(notes_split: false)
    field(:place) { |r| r.place }
    field :address_by_hand
    field :notes_split if notes_split
  end
end
