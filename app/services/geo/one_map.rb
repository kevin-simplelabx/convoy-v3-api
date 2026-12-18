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

    # Up to `limit` places for a name or address typed by a person: [{ lat:, lng:, address: }].
    def search_text(text, limit: 5) = results(text).first(limit).map { point(it) }

    private

    def results(term)
      res = get(term)
      if res.status == 401 # token revoked or expired early: one new token, one more try
        OneMapToken.invalidate!
        res = get(term)
      end
      raise Unavailable, "OneMap answered #{res.status}" unless res.success?

      body = JSON.parse(res.body)
      raise Unavailable, "OneMap refused the request: #{body['error']}" if body["error"].present? # not "not found": never cached as that

      Array(body["results"])
    rescue Faraday::Error, JSON::ParserError => e
      raise Unavailable, e.message
    end

    def point(row)
      { lat: row["LATITUDE"].to_f, lng: row["LONGITUDE"].to_f, address: [ row["BLK_NO"], row["ROAD_NAME"] ].reject { it.blank? || it == "NIL" }.join(" ") }
    end

    def get(term)
      Faraday.get(URL, { searchVal: term, returnGeom: "Y", getAddrDetails: "Y", pageNum: 1 }, "Authorization" => OneMapToken.current) { it.options.timeout = 4 }
    end
  end
end
