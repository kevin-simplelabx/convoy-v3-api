# Request limits per IP (and per email on sign-in). A refused request gets 429 with Retry-After and the usual error body:
# { error: { code: "too_many_requests", message: "Too many tries. Try again in 42 seconds", details: { retry_after: 42 }, fields: [] } }.
# The one-time code steps (Driver app, Client Portal, Convoy App) are not limited when OtpLimits is off (staging).
class Rack::Attack
  PORTAL_SESSION = "/api/v1/portal/session".freeze
  DRIVER_SESSION = "/api/v1/driver/session".freeze
  APP_SESSION = "/api/v1/app/session".freeze

  # The email of a sign-in request (JSON or form body), so one person's account is limited from any IP.
  def self.sign_in_email(req)
    ActionDispatch::Request.new(req.env).request_parameters["email"].to_s.strip.downcase.presence
  rescue ActionDispatch::Http::Parameters::ParseError
    nil
  end

  # Staff sign-in: 10 per minute per IP, 5 per minute per email
  throttle("logins/ip", limit: 10, period: 60) do |req|
    req.ip if req.path == "/api/v1/session" && req.post?
  end
  throttle("logins/email", limit: 5, period: 60) do |req|
    sign_in_email(req) if req.path == "/api/v1/session" && req.post?
  end

  # Convoy OS Forgot Password (sends E8) and Set a New Password: 10 per minute per IP; forgot also 3 per 10 minutes per email
  throttle("staff_password/ip", limit: 10, period: 60) do |req|
    req.ip if req.post? && [ "/api/v1/password/forgot", "/api/v1/password/reset" ].include?(req.path)
  end
  throttle("staff_password/email", limit: 3, period: 600) do |req|
    sign_in_email(req) if req.post? && req.path == "/api/v1/password/forgot"
  end

  # A body field of a sign-in request (JSON or form), normalised, so one person is limited from any IP.
  def self.sign_in_field(req, key)
    ActionDispatch::Request.new(req.env).request_parameters[key].to_s.gsub(/\s+/, "").downcase.presence
  rescue ActionDispatch::Http::Parameters::ParseError
    nil
  end

  # Driver app steps that send a code or a challenge (sign-in SMS, new-device email, Forgot Password, biometric
  # challenge): 30 per minute per IP. Codes are also limited to 5 an hour per mobile / email and purpose (DriverCode).
  DRIVER_CODE_STEPS = [ "#{DRIVER_SESSION}/code", "#{DRIVER_SESSION}/new_device/code", "#{DRIVER_SESSION}/challenge",
                        "/api/v1/driver/password/code" ].freeze
  throttle("driver_code/ip", limit: 30, period: 60) do |req|
    req.ip if OtpLimits.on? && req.post? && DRIVER_CODE_STEPS.include?(req.path)
  end

  # Driver app credential checks (mobile + code, email + password, new-device code, biometric signature, Forgot Password
  # code and reset): 10 per minute per IP, 5 per minute per mobile or email
  DRIVER_CREDENTIALS = [ DRIVER_SESSION, "#{DRIVER_SESSION}/email", "#{DRIVER_SESSION}/new_device", "#{DRIVER_SESSION}/biometric",
                         "/api/v1/driver/password/verify", "/api/v1/driver/password/reset" ].freeze
  throttle("driver_credentials/ip", limit: 10, period: 60) do |req|
    req.ip if OtpLimits.on? && req.post? && DRIVER_CREDENTIALS.include?(req.path)
  end
  throttle("driver_credentials/person", limit: 5, period: 60) do |req|
    if OtpLimits.on? && req.post? && DRIVER_CREDENTIALS.include?(req.path)
      sign_in_field(req, "phone") || sign_in_field(req, "email")
    end
  end

  # The account of a Driver app Bearer token (the JWT's subject), else nil. Only decoded on the paths limited per account.
  def self.driver_account_id(req)
    token = req.get_header("HTTP_AUTHORIZATION").to_s[/\ABearer\s+(\S+)\z/i, 1] or return
    payload = Warden::JWTAuth::TokenDecoder.new.call(token)
    payload["sub"] if payload["scp"] == "driver_account"
  rescue JWT::DecodeError
    nil
  end

  # Driver app boarding pass scans (B10): 60 per minute per driver (else per IP; buses can share a carrier IP). A busy
  # pick-up is a few a minute; the 80-bit code cannot be guessed.
  throttle("driver_scan/account", limit: 60, period: 60) do |req|
    (driver_account_id(req) || req.ip).to_s if req.post? && req.path.match?(%r{\A/api/v1/driver/runs/\d+/scan\z})
  end

  # Driver app Change Password (checks the current password while signed in): 10 per 10 minutes per account. Code checks
  # need no limit here: every code dies after 5 wrong tries (DriverCode).
  throttle("driver_checks/account", limit: 10, period: 600) do |req|
    (driver_account_id(req) || req.ip).to_s if OtpLimits.on? && req.patch? && req.path == "/api/v1/driver/password"
  end

  # Client Portal email step (lookup, send a code): 30 per minute per IP. Codes are also limited to 5 an hour per account.
  throttle("portal_lookup/ip", limit: 30, period: 60) do |req|
    req.ip if OtpLimits.on? && req.post? && [ "#{PORTAL_SESSION}/lookup", "#{PORTAL_SESSION}/code" ].include?(req.path)
  end

  # Client Portal password, code check and set password: 10 per minute per IP, 5 per minute per email
  throttle("portal_credentials/ip", limit: 10, period: 60) do |req|
    req.ip if OtpLimits.on? && req.post? && [ PORTAL_SESSION, "#{PORTAL_SESSION}/verify", "/api/v1/portal/password" ].include?(req.path)
  end
  throttle("portal_credentials/email", limit: 5, period: 60) do |req|
    sign_in_email(req) if OtpLimits.on? && req.post? && [ PORTAL_SESSION, "#{PORTAL_SESSION}/verify" ].include?(req.path)
  end

  # Convoy App steps that send a code or a challenge (Log In by mobile, Work tab, new phone, Create Account, Forgot
  # Password, add / change a mobile or email, Confirm it is you, Face ID): 30 per minute per IP. Codes are also limited to
  # 5 an hour per mobile or email.
  APP_CODE_STEPS = [ "#{APP_SESSION}/code", "#{APP_SESSION}/work/code", "#{APP_SESSION}/new_device/code", "#{APP_SESSION}/challenge",
                     "/api/v1/app/signup/code", "/api/v1/app/password/code", "/api/v1/app/identities/code",
                     "/api/v1/app/identities/confirm/code", "/api/v1/app/biometric/code" ].freeze
  throttle("app_code/ip", limit: 30, period: 60) do |req|
    req.ip if OtpLimits.on? && req.post? && APP_CODE_STEPS.include?(req.path)
  end

  # Convoy App credential checks (codes, passwords, Face ID signatures, reset, Child Sign-In): 10 per minute per IP, 5 per
  # minute per mobile or email
  APP_CREDENTIALS = [ APP_SESSION, "#{APP_SESSION}/email", "#{APP_SESSION}/work", "#{APP_SESSION}/new_device", "#{APP_SESSION}/biometric",
                      "/api/v1/app/signup", "/api/v1/app/password/verify", "/api/v1/app/password/reset",
                      "/api/v1/app/identities/verify", "/api/v1/app/identities/confirm", "/api/v1/app/child/session" ].freeze
  throttle("app_credentials/ip", limit: 10, period: 60) do |req|
    req.ip if OtpLimits.on? && req.post? && APP_CREDENTIALS.include?(req.path)
  end
  throttle("app_credentials/person", limit: 5, period: 60) do |req|
    if OtpLimits.on? && req.post? && APP_CREDENTIALS.include?(req.path)
      sign_in_field(req, "mobile") || sign_in_field(req, "email")
    end
  end

  # Convoy App passwords: 20 Email-tab log-ins an hour per email (any IP), so a password can't be guessed slowly.
  throttle("app_password/email", limit: 20, period: 1.hour) do |req|
    sign_in_field(req, "email") if OtpLimits.on? && req.post? && req.path == "#{APP_SESSION}/email"
  end

  # The account of a Convoy App Bearer token (the JWT's subject), else nil. Only decoded on the paths limited per account.
  def self.app_account_id(req)
    token = req.get_header("HTTP_AUTHORIZATION").to_s[/\ABearer\s+(\S+)\z/i, 1] or return
    payload = Warden::JWTAuth::TokenDecoder.new.call(token)
    payload["sub"] if payload["scp"] == "app_account"
  rescue JWT::DecodeError
    nil
  end

  # Convoy App Manual Invite (which contacts are on Convoy, send invites): 10 calls per 10 minutes per account (else per IP),
  # so nobody can look up who uses Convoy in bulk.
  APP_CONTACTS = [ "/api/v1/app/household/invites", "/api/v1/app/household/invites/check" ].freeze
  throttle("app_contacts/account", limit: 10, period: 600) do |req|
    (app_account_id(req) || req.ip).to_s if req.post? && APP_CONTACTS.include?(req.path)
  end

  # Convoy App checks of the current password or a code while signed in (Change Password, Confirm it is you, turning on
  # Face ID): 10 per 10 minutes per account.
  APP_SIGNED_IN_CHECKS = [ "/api/v1/app/password", "/api/v1/app/identities/confirm", "/api/v1/app/biometric" ].freeze
  throttle("app_checks/account", limit: 10, period: 600) do |req|
    (app_account_id(req) || req.ip).to_s if OtpLimits.on? && !req.get? && !req.delete? && APP_SIGNED_IN_CHECKS.include?(req.path)
  end

  # Convoy App Quick Invite link (open it, ask to join): 20 per minute per IP, so links can't be guessed.
  throttle("app_invite_links/ip", limit: 20, period: 60) do |req|
    req.ip if req.path.start_with?("/api/v1/app/household/links/")
  end

  # The user of a Convoy OS Bearer token (the JWT's subject), else nil. Only decoded on the paths limited per user.
  def self.staff_user_id(req)
    token = req.get_header("HTTP_AUTHORIZATION").to_s[/\ABearer\s+(\S+)\z/i, 1] or return
    payload = Warden::JWTAuth::TokenDecoder.new.call(token)
    payload["sub"] if payload["scp"] == "user"
  rescue JWT::DecodeError
    nil
  end

  # Reading with Claude (every read is a paid call): 10 per minute and 100 per hour per user (else per IP). Each company
  # also has a daily cap (DocumentRead::DAILY_LIMIT) and each read a size cap (Ai::Extract::MAX_INPUT_TOKENS).
  DOCUMENT_READS = "/api/v1/document_reads".freeze
  throttle("document_reads/minute", limit: 10, period: 60) do |req|
    (staff_user_id(req) || req.ip).to_s if req.post? && req.path == DOCUMENT_READS
  end
  throttle("document_reads/hour", limit: 100, period: 1.hour) do |req|
    (staff_user_id(req) || req.ip).to_s if req.post? && req.path == DOCUMENT_READS
  end

  # Road time for the trip form (V8-C3; OSRM today, a paid traffic provider later): 30 per minute per user (else per IP). The FE
  # asks once typing stops, and answers are kept in road_legs.
  throttle("roads_estimate/user", limit: 30, period: 60) do |req|
    (staff_user_id(req) || req.ip).to_s if req.post? && req.path == "/api/v1/roads/estimate"
  end

  # Share Form answers from hired drivers (public): 10 per hour per IP
  throttle("share_forms/ip", limit: 10, period: 1.hour) do |req|
    req.ip if req.post? && req.path.start_with?("/api/v1/public/share_forms/")
  end

  # What's new for the apps (public): 60 per minute per IP
  throttle("app_releases/ip", limit: 60, period: 60) do |req|
    req.ip if req.path.match?(%r{\A/api/v1/apps/[^/]+/releases})
  end

  # Convoy App splash taglines (public, cached): 60 per minute per IP
  throttle("app_taglines/ip", limit: 60, period: 60) do |req|
    req.ip if req.path == "/api/v1/app/taglines"
  end

  # Driver app region list (public, cached): 60 per minute per IP
  throttle("driver_regions/ip", limit: 60, period: 60) do |req|
    req.ip if req.path == "/api/v1/driver/regions"
  end

  # Staff Access confirmation page (public, token in the URL): 30 per 10 minutes per IP, so links can't be guessed
  throttle("domain_confirmations/ip", limit: 30, period: 600) do |req|
    req.ip if req.path.start_with?("/domain_confirmations/")
  end

  # Trip Tracking page and School Run Parent Tracking Links (public, the token is the only key): 30 per minute per IP,
  # 120 per minute per token (a class of parents polling one link)
  TRACKING = %r{\A/api/v1/public/tracking/([^/]+)\z}
  throttle("tracking/ip", limit: 30, period: 60) do |req|
    req.ip if req.get? && req.path.match?(TRACKING)
  end
  throttle("tracking/token", limit: 120, period: 60) do |req|
    req.path[TRACKING, 1] if req.get?
  end

  # Public Booking Form page (V7-E2, Q12: throttles only, no bot check; on production only, or PUBLIC_BOOKING_LIMITS=1).
  # Per IP: page 60 / min, estimate 120 / min (priced as the visitor types), requests 5 / 10 min and 20 / day.
  # Per short name (any IP, so a flood can't fill one company's Bookings): requests 60 / hour.
  PUBLIC_BOOKING = %r{\A/api/v1/public/booking_forms/([^/]+)(?:/(estimate|requests))?\z}
  def self.public_booking_limits? = Rails.env.production? || ENV["PUBLIC_BOOKING_LIMITS"] == "1"

  # [slug, step] of a public booking call (step nil = the page), else nil.
  def self.public_booking(req)
    return unless public_booking_limits?

    m = req.path.match(PUBLIC_BOOKING) or return
    step = m[2]
    [ m[1].downcase, step ] if step ? req.post? : req.get?
  end

  throttle("public_booking_page/ip", limit: 60, period: 60) do |req|
    call = public_booking(req)
    req.ip if call && call.last.nil?
  end
  throttle("public_booking_estimate/ip", limit: 120, period: 60) do |req|
    req.ip if public_booking(req)&.last == "estimate"
  end
  throttle("public_booking_requests/ip", limit: 5, period: 600) do |req|
    req.ip if public_booking(req)&.last == "requests"
  end
  throttle("public_booking_requests/ip_day", limit: 20, period: 1.day) do |req|
    req.ip if public_booking(req)&.last == "requests"
  end
  throttle("public_booking_requests/slug", limit: 60, period: 1.hour) do |req|
    slug, step = public_booking(req)
    slug if step == "requests"
  end

  # Public booking link (V8-B2; production only, like the public form): pages 60 / min per IP, Cancel / Accept Changes
  # 10 / min per IP. The last 4 digits also lock per booking (BookingLinks::Guard) and unknown IDs are limited per IP in
  # the controller (BookingLinks::Misses).
  BOOKING_LINK = %r{\A/api/v1/public/(?:bookings|view)/[^/]+(/(?:cancel|accept))?\z}
  throttle("booking_link_page/ip", limit: 60, period: 60) do |req|
    req.ip if public_booking_limits? && req.get? && (m = req.path.match(BOOKING_LINK)) && m[1].nil?
  end
  throttle("booking_link_actions/ip", limit: 10, period: 60) do |req|
    req.ip if public_booking_limits? && req.post? && req.path.match(BOOKING_LINK)&.[](1)
  end

  # Throttle general API: 300 per minute per IP
  throttle("api/ip", limit: 300, period: 60) do |req|
    req.ip if req.path.start_with?("/api/")
  end

  self.throttled_responder = lambda do |req|
    data = req.env["rack.attack.match_data"] || {}
    period = data[:period].to_i
    wait = period.positive? ? period - (data[:epoch_time].to_i % period) : 60
    body = ApiError.body(code: "too_many_requests", message: "Too many tries. Try again in #{wait} seconds", details: { retry_after: wait })
    [ 429, { "content-type" => "application/json", "retry-after" => wait.to_s }, [ body.to_json ] ]
  end
end
