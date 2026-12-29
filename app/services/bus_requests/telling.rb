# When the drivers and the other parents hear about a confirmed request (V9-E2 / E3, When to Tell Them). Kept on the request
# (tell_*) until its route changes are written, which can be weeks later: once the parent agrees or pays. Then the route changes
# (RouteChanges) say who was told. Nothing picked: the drivers on the last working day before at 9:00 AM, the parents at once.
module BusRequests
  module Telling
    module_function

    # The columns for what the form sends ({ driver_mode, driver_at, others_mode, others_at }, as on Edit Trip). day: the first day the
    # routes differ; a picked time is after now and before it.
    def columns(tell, day:, now: Time.current)
      t = tell.to_h.symbolize_keys.compact_blank
      driver, driver_at = side(t, :driver, %w[now at], day, now)
      others, others_at = side(t, :others, RouteChange::OTHERS_MODES, day, now)
      { tell_driver_mode: driver, tell_driver_at: driver_at, tell_others_mode: others, tell_others_at: others_at }
    end

    def side(tell, who, modes, day, now)
      at = tell[:"#{who}_at"]
      mode = (tell[:"#{who}_mode"] || ("at" if at))&.to_s
      fail!("Pick when to tell them from the list", "#{who}_mode", "not_in_list") unless mode.nil? || modes.include?(mode)
      return [ mode, nil ] unless mode == "at"

      time = Time.zone.iso8601(at.to_s)
      fail!("Pick a time to tell them between now and the day before the change", "#{who}_at") unless time > now && time < [ day, now.to_date ].compact.max.in_time_zone
      [ mode, time ]
    rescue ArgumentError
      fail!("The time to tell them cannot be read. Pick a date and a time", "#{who}_at")
    end

    # For RouteChanges::Record. A time that passed while waiting for the parent is now.
    def of(req, now: Time.current)
      %i[driver others].each_with_object({}) do |who, out|
        mode, at = req.public_send(:"tell_#{who}_mode"), req.public_send(:"tell_#{who}_at")
        mode, at = "now", nil if mode == "at" && at <= now
        out.merge!({ "#{who}_mode": mode, "#{who}_at": at }.compact)
      end
    end

    # Who has been told. after: agree | pay while it waits for the parent (nothing is told before); then each side is waiting (at =
    # when) | told (at) | not_told (Do Not Tell) | no_driver; others is null when no other parent's times change. nil: no bus changes.
    def json(req)
      if req.live_status == "Accepted" && !req.renew && req.sessions.any?(&:picked?)
        { after: req.kind == "new" ? "pay" : "agree", can_tell_now: false, driver: picked(req, :driver), others: picked(req, :others) }
      elsif (list = req.route_changes.to_a).any?
        { after: nil, can_tell_now: list.any?(&:driver_waiting?) || list.any?(&:others_waiting?), driver: driver(list), others: others(list), route_change_ids: list.map(&:id) }
      end
    end

    # Tell everyone still waiting now (not those the office chose not to tell).
    def now!(req)
      list = req.route_changes.select { it.driver_waiting? || it.others_waiting? }
      raise ApplicationService::Error.new("Everyone has been told already", code: "not_waiting") if list.empty?

      list.each do |c|
        RouteChanges::ChangeTell.call(c, { driver_mode: ("now" if c.driver_waiting?), others_mode: ("now" if c.others_waiting?) })
      end
      req.route_changes.reset
    end

    def picked(req, who) = { state: "waiting", mode: req.public_send(:"tell_#{who}_mode"), at: req.public_send(:"tell_#{who}_at") }

    def driver(list)
      wait = list.select(&:driver_waiting?)
      return { state: "waiting", at: wait.map(&:tell_driver_at).min } if wait.any?

      sent = list.filter_map(&:driver_sent_at).max
      sent ? { state: "told", at: sent, count: list.sum(&:drivers_told) } : { state: "no_driver", at: nil }
    end

    def others(list)
      list = list.select(&:others)
      return if list.empty?

      wait = list.select(&:others_waiting?)
      return { state: "waiting", at: wait.map(&:tell_others_at).min, families: list.sum(&:families) } if wait.any?

      sent = list.filter_map(&:others_sent_at).max
      { state: sent ? "told" : "not_told", at: sent, families: list.sum(&:families), count: list.sum(&:others_told) }
    end

    def fail!(text, key, code = nil) = raise(ApplicationService::Error.new(text, field: "tell.#{key}", field_code: code))
  end
end
