# A trip's Standby Area (Convoy OS only). same = At the First Pick-up Point; at_first_point also when the S pin is within 20 m
# of the first pick-up point (the Driver app then treats it as reporting there: the trip form's 20 m line).
class TripStandbyBlueprint < ApplicationBlueprint
  extend PlaceBlueprint

  fields :same, :location, :minutes, :lat, :lng, :address, :note, :street_view_url
  place_fields
  field(:report_time) { |s| Clock.hm(s.report_time) }
  field(:at_first_point) { |s| s.at_first_point?(s.trip.stops_in(1).first&.then { [ it.lat, it.lng ] }) }
  field(:photos) { |s| s.photos.map { |p| { id: p.id, position: p.position }.merge(p.decorate.photo_info) } }
end
