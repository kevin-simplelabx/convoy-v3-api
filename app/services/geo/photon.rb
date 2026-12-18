# Places in Singapore from Photon (OpenStreetMap), used when OneMap cannot be reached.
module Geo
  class Photon
    URL = "https://photon.komoot.io".freeze

    class << self
      attr_writer :client

      def client = @client ||= new
    end

    # [{ lat:, lng:, address:, name:, postal: }]; [] when nothing is found or Photon cannot be reached.
    def search_text(text, limit: 5)
      features("/api/", { q: text, limit:, lang: "en", lat: 1.3521, lon: 103.8198, bbox: "103.59,1.16,104.09,1.48" }).filter_map { point(it) }
    end

    # The place at a map position, or nil.
    def reverse(lat, lng) = features("/reverse", { lat:, lon: lng, lang: "en", limit: 1 }).filter_map { point(it) }.first

    private

    def features(path, params)
      res = Faraday.get(URL + path, params) { it.options.timeout = 4 }
      res.success? ? Array(JSON.parse(res.body)["features"]) : []
    rescue Faraday::Error, JSON::ParserError
      []
    end

    def point(feature)
      lng, lat = feature.dig("geometry", "coordinates")
      return if lat.nil? || lng.nil?

      p = feature["properties"] || {}
      { lat: lat.to_f, lng: lng.to_f, address: [ [ p["housenumber"], p["street"] ].compact_blank.join(" ").presence, p["postcode"] ].compact_blank.join(", "),
        name: p["name"].presence, postal: p["postcode"].presence }
    end
  end
end
