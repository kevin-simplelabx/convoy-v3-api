# Distances on the map.
module Geo
  EARTH_M = 6_371_000.0

  module_function

  # Metres between two [lat, lng] points (haversine).
  def metres(a, b)
    lat1, lng1, lat2, lng2 = [ *a, *b ].map { |v| v.to_f * Math::PI / 180 }
    h = (Math.sin((lat2 - lat1) / 2)**2) + (Math.cos(lat1) * Math.cos(lat2) * (Math.sin((lng2 - lng1) / 2)**2))
    2 * EARTH_M * Math.asin(Math.sqrt(h))
  end

  # Straight-line km from a school to a home as every fare counts it: +0.05 km, rounded up to 0.1 km (Convoy OS distKm).
  def fare_km(a, b) = ((metres(a, b) / 1000.0) + 0.05).round(6).ceil(1)

  # A Singapore postal code on the map ({ lat:, lng:, address: }), or nil when OneMap does not know it or cannot be reached
  # now: the caller saves the record without a point. The one lookup of Convoy OS and the Convoy App, so both work out the
  # same distance and fare. Callers that must tell the two apart use Geo::OneMap.lookup.
  def locate(postal)
    OneMap.lookup(postal)
  rescue OneMap::Unavailable
    nil
  end

  # Is a [lat, lng] point inside a ring of [lat, lng] points (ray casting)?
  def inside?(point, ring)
    lat, lng = point.map(&:to_f)
    inside = false
    ring.each_with_index do |a, i|
      b = ring[i - 1]
      ya, xa = a.map(&:to_f)
      yb, xb = b.map(&:to_f)
      inside = !inside if ((ya > lat) != (yb > lat)) && (lng < ((xb - xa) * (lat - ya) / (yb - ya)) + xa)
    end
    inside
  end
end
