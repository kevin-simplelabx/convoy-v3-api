# Places for a name or address typed by a person. OneMap first; when it cannot be reached, Photon. Answers are kept for an
# hour per text (a Photon answer is not kept). { places: [{ lat:, lng:, address:, name:, postal: }], source: "onemap" | "photon" }
module Geo
  class Search < ApplicationService
    TTL = 1.hour
    MAX = 10

    def initialize(text:, limit: 5)
      @text = text.to_s.squish
      @limit = limit.to_i.clamp(1, MAX)
    end

    def call
      raise Error, "Type at least 2 characters" if @text.length < 2

      key = [ "geo:search", @text.downcase, @limit ]
      Rails.cache.read(key) || find.tap { Rails.cache.write(key, it, expires_in: TTL) if it[:source] == "onemap" }
    end

    private

    def find
      { places: Geo::OneMap.client.search_text(@text, limit: @limit), source: "onemap" }
    rescue Geo::OneMap::Unavailable => e
      Rails.error.report(e, handled: true)
      { places: Geo::Photon.client.search_text(@text, limit: @limit), source: "photon" }
    end
  end
end
