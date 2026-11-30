# The child's rotating boarding pass (Q4, TOTP-style). The child's phone makes it offline from the session's pass key:
#   step = floor(unix_seconds / 30)
#   code = first 20 hex chars (lower case) of HMAC-SHA256(key = hex-decoded secret, message = "<pass_id>:<step>")
#   QR text = "CVP1.<pass_id>.<step>.<code>"
# The server checks it (B10: the Driver app sends the scanned text): the session must still exist (signed out = refused),
# the code must match, and the step must be within DRIFT of now (current window ± 1, for phone clocks that are a little
# off). A photo or screenshot is useless after about a minute. The Driver app's scan (DriverApp::Scan, B10) calls check;
# the phone draws codes on server time (server_time in the key: the phone keeps the offset from its own clock).
module ConvoyApp
  module ChildLogin
    module Pass
      PREFIX = "CVP1".freeze
      PERIOD = 30
      DRIFT = 1

      # state: ok | old (genuine but outside the window: "Old code") | invalid (not a pass, wrong code, or signed out).
      Result = Data.define(:state, :session)

      module_function

      def step(at = Time.current) = at.to_i / PERIOD

      def code(secret, pass_id, step) = OpenSSL::HMAC.hexdigest("SHA256", [ secret ].pack("H*"), "#{pass_id}:#{step}")[0, 20]

      def text(session, at: Time.current)
        s = step(at)
        "#{PREFIX}.#{session.pass_id}.#{s}.#{code(session.pass_secret, session.pass_id, s)}"
      end

      # What the phone needs to draw passes (sign-in answer, GET /app/child/pass_key).
      def key(session, at: Time.current)
        { id: session.pass_id, secret: session.pass_secret, period: PERIOD, format: "#{PREFIX}.<id>.<step>.<code>", server_time: at.iso8601(3) }
      end

      def check(text, at: Time.current)
        prefix, pass_id, raw_step, given = text.to_s.strip.split(".", 4)
        return Result.new("invalid", nil) unless prefix == PREFIX && pass_id.present? && raw_step.to_s.match?(/\A\d{1,12}\z/) && given.present?

        session = ChildSession.includes(:dependant).find_by(pass_id:)
        s = raw_step.to_i
        return Result.new("invalid", nil) unless session && ActiveSupport::SecurityUtils.secure_compare(given, code(session.pass_secret, pass_id, s))

        Result.new((s - step(at)).abs <= DRIFT ? "ok" : "old", session)
      end
    end
  end
end
