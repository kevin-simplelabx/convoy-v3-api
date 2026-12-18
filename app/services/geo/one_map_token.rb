# The OneMap access token (valid about 3 days). Fetched with the account in ENV (ONEMAP_EMAIL, ONEMAP_PASSWORD), kept in
# Rails.cache with its expiry, and renewed before it runs out. Only the backend holds it: the apps call our /geo endpoints.
module Geo
  class OneMapToken
    URL = "https://www.onemap.gov.sg/api/auth/post/getToken".freeze
    KEY = "onemap:token".freeze
    RENEW_BEFORE = 6.hours # a token with less time left than this is replaced
    LOCK = 7_301_001 # pg advisory lock: one request fetches, the others wait and then read the cache

    class << self
      # The token to send in the Authorization header. Raises Geo::OneMap::Unavailable when no token can be had.
      def current
        cached || renew { cached || fetch }
      end

      # Forget the token (OneMap answered 401 with it) so the next `current` fetches a new one.
      def invalidate! = Rails.cache.delete(KEY)

      # Fetch a new token now, even when the cached one is still good (the daily job).
      def refresh! = renew { fetch }

      private

      def cached
        saved = Rails.cache.read(KEY)
        saved[:token] if saved && saved[:expires_at] > RENEW_BEFORE.from_now.to_i
      end

      def renew
        ApplicationRecord.transaction do
          ApplicationRecord.connection.execute("SELECT pg_advisory_xact_lock(#{LOCK})")
          yield
        end
      end

      def fetch
        email, password = ENV.values_at("ONEMAP_EMAIL", "ONEMAP_PASSWORD")
        raise Geo::OneMap::Unavailable, "ONEMAP_EMAIL / ONEMAP_PASSWORD are not set" if email.blank? || password.blank?

        res = Faraday.post(URL, { email:, password: }.to_json, "Content-Type" => "application/json") { it.options.timeout = 8 }
        raise Geo::OneMap::Unavailable, "OneMap token request answered #{res.status}" unless res.success?

        body = JSON.parse(res.body)
        token, expires_at = body["access_token"], body["expiry_timestamp"].to_i
        raise Geo::OneMap::Unavailable, "OneMap sent no token" if token.blank? || expires_at <= Time.current.to_i

        Rails.cache.write(KEY, { token:, expires_at: }, expires_in: [ expires_at - Time.current.to_i, 1.minute ].max)
        token
      rescue Faraday::Error, JSON::ParserError => e
        raise Geo::OneMap::Unavailable, e.message
      end
    end
  end
end
