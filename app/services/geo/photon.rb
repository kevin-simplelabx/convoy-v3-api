# Places in Singapore from Photon (OpenStreetMap), used when OneMap cannot be reached.
module Geo
  class Photon
    URL = "https://photon.komoot.io/api/".freeze

    class << self
      attr_writer :client

      def client = @client ||= new
    end

    # [{ lat:, lng:, address: }]; [] when nothing is found or Photon cannot be reached.
    def search_text(text, limit: 5)
      res = Faraday.get(URL, { q: text, limit:, lang: "en", lat: 1.3521, lon: 103.8198, bbox: "103.59,1.16,104.09,1.48" }) { it.options.timeout = 4 }
      return [] unless res.success?

      Array(JSON.parse(res.body)["features"]).filter_map do |f|
        lng, lat = f.dig("geometry", "coordinates")
        next if lat.nil? || lng.nil?

        p = f["properties"] || {}
        { lat: lat.to_f, lng: lng.to_f, address: [ p["name"], p["street"], p["postcode"] ].compact_blank.uniq.join(", ") }
      end
    rescue Faraday::Error, JSON::ParserError
      []
    end
  end
end
