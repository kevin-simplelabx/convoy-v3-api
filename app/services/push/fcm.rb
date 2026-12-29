# Firebase Cloud Messaging HTTP v1: one message to one phone token (Android, and iOS through the project's APNs key). The
# OAuth token comes from the service account (googleauth) and is reused until a minute before it expires.
module Push
  class Fcm
    SCOPE = "https://www.googleapis.com/auth/firebase.messaging".freeze
    # Error codes that mean the token is no use any more (app removed, malformed). SENDER_ID_MISMATCH (a token from
    # another Firebase project) is not one: it is a set-up error, raised and reported, and the token is kept.
    GONE = %w[UNREGISTERED].freeze
    QUIET_CHANNEL = "quiet".freeze
    # alert: the Driver app's "New trip or notice" bell, on its own Android channel (made by the app with res/raw/alert_new_trip)
    # and the sound file shipped in the iOS bundle (API-ISSUES #46).
    ALERT_CHANNEL = "trip_alerts".freeze
    ALERT_SOUND = { android: "alert_new_trip", ios: "alert_new_trip.caf" }.freeze

    # alert: :route — a stop changed while the bus is on the way (V9-D1): its own channel and sound file, so the driver hears it is not a new trip.
    ROUTE_CHANNEL = "route_alerts".freeze
    ROUTE_SOUND = { android: "alert_stop_moved", ios: "alert_stop_moved.caf" }.freeze

    def initialize(credentials_json)
      @project_id = JSON.parse(credentials_json).fetch("project_id")
      @credentials = Google::Auth::ServiceAccountCredentials.make_creds(json_key_io: StringIO.new(credentials_json), scope: SCOPE)
      @lock = Mutex.new
      @http = Faraday.new("https://fcm.googleapis.com", request: { open_timeout: 5, timeout: 10 })
    end

    # :sent, or :unregistered (forget the token). Raises Push::Error on anything else.
    def deliver(token:, title:, body:, data:, silent: false, alert: false)
      res = @http.post("/v1/projects/#{@project_id}/messages:send", { message: message(token, title, body, data, silent:, alert:) }.to_json,
                       "Authorization" => "Bearer #{access_token}", "Content-Type" => "application/json")
      return :sent if res.success?
      return :unregistered if gone?(res)

      raise Error, "FCM #{res.status}: #{res.body.to_s.truncate(300)}"
    rescue Faraday::Error, Signet::AuthorizationError => e
      raise Error, "FCM #{e.class}: #{e.message.truncate(300)}"
    end

    private

    # silent: no sound key on iOS, and the app's Android channel "quiet" (made by the app without sound). alert: the app's
    # "trip_alerts" channel and sound. Otherwise the default sound.
    def message(token, title, body, data, silent: false, alert: false)
      android, aps =
        if silent then [ { channel_id: QUIET_CHANNEL }, {} ]
        elsif alert == :route then [ { channel_id: ROUTE_CHANNEL, sound: ROUTE_SOUND[:android] }, { sound: ROUTE_SOUND[:ios] } ]
        elsif alert then [ { channel_id: ALERT_CHANNEL, sound: ALERT_SOUND[:android] }, { sound: ALERT_SOUND[:ios] } ]
        else [ { sound: "default" }, { sound: "default" } ]
        end
      { token:, notification: { title:, body: }, data:,
        android: { priority: "high", notification: android },
        apns: { headers: { "apns-priority" => "10" }, payload: { aps: } } }
    end

    def access_token
      @lock.synchronize do
        @credentials.fetch_access_token! if @credentials.access_token.nil? || @credentials.expires_within?(60)
        @credentials.access_token
      end
    end

    def gone?(res)
      error = JSON.parse(res.body.to_s)["error"] || {}
      codes = Array(error["details"]).filter_map { it["errorCode"] }
      res.status == 404 || codes.intersect?(GONE) || (error["status"] == "INVALID_ARGUMENT" && error["message"].to_s.include?("registration token"))
    rescue JSON::ParserError
      res.status == 404
    end
  end
end
