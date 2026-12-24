# The Driver app's status message (V6-B1, POST /driver/status): { shift, loc, perm: { loc, always, batt, notif }, at }, sent at
# once when the shift, the location permission, phone Location or the GPS fix change, and every 2 minutes while On Shift (once on
# Off Shift, then no more; the app queues only the latest). The row is overwritten; a message older than the stored one (by `at`)
# changes nothing. Any message counts as "the phone is alive" (received_at, the session's last_seen_at). It does not change the
# shift: that stays in PUT /driver/shift, which keeps the on-a-trip rule. Returns { recorded:, shift: } (shift = the server's).
module DriverApp
  class ReportStatus < ApplicationService
    PERM_LOCATIONS = { "precise" => "precise", "approximate" => "approximate", "approx" => "approximate", "off" => "off" }.freeze

    def initialize(jwt:, params:)
      @jwt = jwt
      @account = jwt.driver_account
      @params = params
    end

    def call
      attrs = parse
      now = Time.current
      recorded = @account.with_lock { write(attrs, now) }
      touch_session(now)
      { recorded:, shift: Shift.on?(@account) }
    end

    private

    def parse
      shift = ActiveModel::Type::Boolean.new.cast(@params[:shift])
      raise error(:shift, "must be true or false") if shift.nil?

      loc = @params[:loc].to_s
      raise error(:loc, "is not on the list") unless DriverAppStatus::LOCS.include?(loc)

      perm = @params[:perm].respond_to?(:to_h) ? @params[:perm].to_h.symbolize_keys : {}
      perm_location = PERM_LOCATIONS[perm[:loc].to_s.presence || "precise"]
      raise error(:perm, "loc is not precise, approximate or off") unless perm_location

      { shift:, loc:, perm_location:, perm_always: flag(perm[:always]), perm_battery: flag(perm[:batt]), perm_notifications: flag(perm[:notif]),
        reported_at: reported_at }
    end

    def write(attrs, now)
      row = @account.app_status || @account.build_app_status
      if row.persisted? && row.reported_at >= attrs[:reported_at]
        row.update_columns(received_at: now) # rubocop:disable Rails/SkipsModelValidations
        return false
      end

      row.assign_attributes(attrs.merge(driver_phone_id: @jwt.driver_phone_id, received_at: now))
      row.loc_since = row.new_record? || row.loc_changed? ? attrs[:reported_at] : row.loc_since
      row.save!
      true
    end

    # The phone's time, never in the future (a clock that runs fast) and not older than a day.
    def reported_at
      given = @params[:at].presence && Time.zone.iso8601(@params[:at].to_s)
      [ given || Time.current, Time.current ].min
    rescue ArgumentError
      raise error(:at, "is not a time")
    end

    # perm.always / batt / notif: true when missing (an older app that does not know the key).
    def flag(value) = value.nil? ? true : ActiveModel::Type::Boolean.new.cast(value) == true

    def error(key, text)
      ApplicationService::Error.new("The phone's status the app sent is not valid (#{key} #{text}). Update the app and try again", code: "invalid", field: key, details: { key => [ text ] })
    end

    def touch_session(now)
      return unless @jwt.driver_app_session_id

      ActsAsTenant.without_tenant { DriverAppSession.where(id: @jwt.driver_app_session_id).update_all(last_seen_at: now) } # rubocop:disable Rails/SkipsModelValidations
    end
  end
end
