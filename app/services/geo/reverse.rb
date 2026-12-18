# The place at a map position (a dragged pin): OneMap first, Photon when OneMap cannot be reached. Kept for a day per spot of
# about 1 m (a Photon answer is not kept). { place: { lat:, lng:, address:, name:, postal: } | nil, source: "onemap" | "photon" }
module Geo
  class Reverse < ApplicationService
    TTL = 1.day

    def initialize(lat:, lng:)
      @lat = Float(lat, exception: false)
      @lng = Float(lng, exception: false)
    end

    def call
      raise Error, "lat and lng must be numbers" unless @lat && @lng && @lat.abs <= 90 && @lng.abs <= 180

      key = [ "geo:reverse", @lat.round(5), @lng.round(5) ]
      Rails.cache.read(key) || find.tap { Rails.cache.write(key, it, expires_in: TTL) if it[:source] == "onemap" }
    end

    private

    def find
      { place: Geo::OneMap.client.reverse(@lat, @lng), source: "onemap" }
    rescue Geo::OneMap::Unavailable => e
      Rails.error.report(e, handled: true)
      { place: Geo::Photon.client.reverse(@lat, @lng), source: "photon" }
    end
  end
end
