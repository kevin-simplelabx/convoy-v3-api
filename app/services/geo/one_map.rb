# Singapore postal codes on the map through the OneMap search API (needs a token: Geo::OneMapToken). Answers are
# kept in postal_geocodes. Tests swap the client for a fake (spec/support/fake_one_map.rb).
module Geo
  class OneMap
    URL = "https://www.onemap.gov.sg/api/common/elastic/search".freeze
    Unavailable = Class.new(StandardError)

    class << self
      attr_writer :client

      def client = @client ||= new

      # { lat:, lng:, address: } for a 6-digit postal code, or nil when OneMap does not know it.
      # Raises Unavailable when OneMap cannot be reached (nothing is cached then).
      def lookup(postal)
        postal = postal.to_s.gsub(/\D/, "")
        return nil unless postal.match?(/\A\d{6}\z/)

        row = PostalGeocode.find_by(country: "SG", postal:)
        return row.point if row && !row.stale?

        hit = client.search(postal)
        PostalGeocode.upsert({ country: "SG", postal:, found: hit.present?, lat: hit&.dig(:lat), lng: hit&.dig(:lng), address: hit&.dig(:address),
                               looked_up_at: Time.current }, unique_by: %i[country postal])
        hit
      end
    end

    def search(postal)
      row = results(postal).find { it["POSTAL"] == postal }
      row && point(row)
    end

    # Up to `limit` places for a name or address typed by a person: [{ lat:, lng:, address:, name:, postal: }].
    def search_text(text, limit: 5) = results(text).first(limit).map { point(it) }

    REVERSE_URL = "https://www.onemap.gov.sg/api/public/revgeocode".freeze

    # The nearest building to a map position: { lat:, lng:, address:, name:, postal: }, or nil when there is none within 40 m.
    def reverse(lat, lng)
      body = fetch_json(REVERSE_URL, { location: "#{lat},#{lng}", buffer: 40, addressType: "All", otherFeatures: "N" })
      row = Array(body["GeocodeInfo"]).first or return nil
      { lat: row["LATITUDE"].to_f, lng: row["LONGITUDE"].to_f, address: [ row["BLOCK"], row["ROAD"] ].reject { blank_value?(it) }.join(" "),
        name: (row["BUILDINGNAME"] unless blank_value?(row["BUILDINGNAME"])), postal: row["POSTALCODE"].presence }
    end

    private

    def results(term)
      Array(fetch_json(URL, { searchVal: term, returnGeom: "Y", getAddrDetails: "Y", pageNum: 1 })["results"])
    end

    # The answer of a OneMap call as a Hash; a 401 (token revoked or expired early) gets one new token and one more try.
    def fetch_json(url, params)
      res = get(url, params)
      if res.status == 401
        OneMapToken.invalidate!
        res = get(url, params)
      end
      raise Unavailable, "OneMap answered #{res.status}" unless res.success?

      body = JSON.parse(res.body)
      raise Unavailable, "OneMap refused the request: #{body['error']}" if body["error"].present? # not "not found": never cached as that

      body
    rescue Faraday::Error, JSON::ParserError => e
      raise Unavailable, e.message
    end

    def point(row)
      { lat: row["LATITUDE"].to_f, lng: row["LONGITUDE"].to_f, address: [ row["BLK_NO"], row["ROAD_NAME"] ].reject { blank_value?(it) }.join(" "),
        name: (row["BUILDING"] unless blank_value?(row["BUILDING"])), postal: row["POSTAL"].presence }
    end

    # OneMap writes NIL for a part a place does not have.
    def blank_value?(value) = value.blank? || value == "NIL"

    def get(url, params)
      Faraday.get(url, params, "Authorization" => OneMapToken.current) { it.options.timeout = 4 }
    end
  end
end
