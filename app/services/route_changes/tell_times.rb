# When the driver and the others are told (prototype trip-chg.js tcCw / tcErr). What the form sends:
#   { driver_mode: now | at, driver_at:, others_mode: now | at | none, others_at: }
# Nothing sent for the driver: the last working day before the change at 9:00 AM, now when that has passed. The others: now.
# A picked time is after now and before the change; a run already on the road is told at once.
module RouteChanges
  class TellTimes
    OTHERS = { "parents" => "parents", "riders" => "riders" }.freeze

    def initialize(change, audience, tell, now: Time.current)
      @change = change
      @audience = audience
      @tell = tell.to_h.symbolize_keys.compact_blank
      @now = now
    end

    # nil: no driver yet; they see the new details when they are assigned.
    def driver_at
      return if @audience.drivers.empty?

      at = @tell[:driver_at]
      case mode(:driver_mode, %w[now at], at)
      when "now" then @now
      when "at" then check!(parse(at, :driver_at), :driver_at, "the driver")
      else RouteChanges.last_working_day_at(@audience.before_date, now: @now) || @now
      end
    end

    # [mode, time]
    def others
      return [ "none", nil ] unless @change.others

      at = @tell[:others_at]
      case mode(:others_mode, RouteChange::OTHERS_MODES, at)
      when "none" then [ "none", nil ]
      when "at" then [ "at", check!(parse(at, :others_at), :others_at, "the #{OTHERS.fetch(@change.others)}") ]
      else [ "now", @now ]
      end
    end

    private

    def mode(key, allowed, at)
      value = (@tell[key] || ("at" if at))&.to_s
      return value if value.nil? || allowed.include?(value)

      raise ApplicationService::Error.new("Pick when to tell them from the list", code: "not_in_list", field: :"tell.#{key}")
    end

    def parse(value, key)
      return value.in_time_zone if value.respond_to?(:in_time_zone) && !value.is_a?(String)

      Time.zone.iso8601(value.to_s)
    rescue ArgumentError
      raise ApplicationService::Error.new("The time to tell them cannot be read. Pick a date and a time", field: :"tell.#{key}")
    end

    def check!(at, key, who)
      return at if at > @now && at < @audience.before

      raise ApplicationService::Error.new("Pick a time to tell #{who}, after now and before the change", field: :"tell.#{key}")
    end
  end
end
