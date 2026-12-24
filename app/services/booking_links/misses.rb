# Unknown Booking IDs / view-only IDs per IP on the public booking link (V8-B2): 20 an hour, then 429 for the rest of the
# hour, so IDs can't be guessed (32^8 IDs). Rack::Attack only sees the request, so the controller counts its 404s here.
# On when the public booking limits are (production, or PUBLIC_BOOKING_LIMITS=1).
module BookingLinks
  module Misses
    LIMIT = 20
    PERIOD = 1.hour

    module_function

    def on? = Rack::Attack.public_booking_limits?

    def blocked?(ip, now = Time.current) = on? && Rails.cache.read(key(ip, now)).to_i >= LIMIT

    def add(ip, now = Time.current)
      return unless on?

      Rails.cache.increment(key(ip, now), 1, expires_in: PERIOD)
    end

    # Seconds until the hour's count ends.
    def retry_after(now = Time.current) = PERIOD.to_i - (now.to_i % PERIOD.to_i)

    def key(ip, now) = "booking_link_misses:#{ip}:#{now.to_i / PERIOD.to_i}"
  end
end
