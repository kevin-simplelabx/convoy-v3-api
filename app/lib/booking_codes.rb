# Booking ID and view-only ID (V8-B1; prototype logic/bk-link.js): 8 characters from an alphabet without 0, O, 1 and I,
# random (SecureRandom), never in order. Unique across all companies; a view-only ID is never equal to any Booking ID.
# Links: <BOOKING_WEB_URL>/booking/CODE (the booker: change / cancel) and /view/VCODE (passengers: view only).
module BookingCodes
  ALPHABET = "23456789ABCDEFGHJKLMNPQRSTUVWXYZ".freeze
  LENGTH = 8
  FORMAT = /\A[2-9A-HJ-NP-Z]{8}\z/
  DEFAULT_HOST = "https://convoy.sg".freeze

  module_function

  # A new ID not used as a Booking ID or a view-only ID (except: also not this one, the booking's other ID).
  def generate(except: nil)
    loop do
      code = Array.new(LENGTH) { ALPHABET[SecureRandom.random_number(ALPHABET.size)] }.join
      next if code == except

      return code unless Booking.unscoped.where(code:).or(Booking.unscoped.where(view_code: code)).exists?
    end
  end

  # What was typed or pasted, as an ID: a full …/booking/X or …/view/X link, small letters, spaces and dashes are fine.
  def normalize(input)
    text = input.to_s
    text = Regexp.last_match(1) if text =~ %r{(?:booking|view)/([a-z0-9-]+)}i
    text.upcase.gsub(/[^A-Z0-9]/, "")
  end

  def valid?(input) = FORMAT.match?(normalize(input))

  def host = ENV.fetch("BOOKING_WEB_URL", DEFAULT_HOST).chomp("/")
  def booking_url(code) = "#{host}/booking/#{code}"
  def view_url(view_code) = "#{host}/view/#{view_code}"
end
