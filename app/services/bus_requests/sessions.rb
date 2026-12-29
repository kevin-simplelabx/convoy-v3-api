# What a bus request asks of each session (Convoy OS amSes / amOp / pcOf), the one rule for the bus answer and for the
# route plan change: new = join; change of address = move; change of service = join for an added session, leave for a
# dropped one; stop = leave from the day after the last day. `on` = the first day the routes differ. `date` = the date on
# the request (start, move or last day), or another one the office tries.
module BusRequests
  module Sessions
    Ask = Data.define(:session, :operation, :rid, :on, :home, :stop_name)

    module_function

    def of(req, date: date(req))
      wanted(req).map do |session, operation|
        Ask.new(session:, operation:, rid: req.school_rider&.rid, on: starts(req, date), home: home(req, session), stop_name: stop_name(req, session))
      end
    end

    def wanted(req)
      case req.kind
      when "new" then both(req).index_with("join")
      when "adr" then both(req).index_with("move")
      when "svc"
        now, before = both(req), { "AM" => req.old_am, "PM" => req.old_pm }.reject { |_, on| on == false }.keys
        (now - before).index_with("join").merge((before - now).index_with("leave")).sort.to_h
      when "stop" then both(req.school_rider || req).index_with("leave")
      else {}
      end
    end

    def both(it) = [ ("AM" if it.am), ("PM" if it.pm) ].compact

    def date(req)
      case req.kind
      when "new" then req.start_on
      when "stop" then req.last_on
      else req.effective_on
      end
    end

    def starts(req, date) = req.kind == "stop" ? date && (date + 1) : date

    # The afternoon uses the drop-off point when the parent gave a different one. A child who only changes sessions keeps
    # the home on the rider list.
    def home(req, session)
      return { ll: point(req.dropoff_lat, req.dropoff_lng), postal: req.dropoff_postal } if session == "PM" && req.dropoff_postal

      place = %w[svc stop].include?(req.kind) && req.school_rider&.lat ? req.school_rider : req
      { ll: point(place.lat, place.lng), postal: place.postal.to_s.gsub(/\D/, "") }
    end

    def point(lat, lng) = lat && [ lat.to_f, lng.to_f ]

    # The name of the stop if the child needs a new one: the one the office typed, else the address without its postal code.
    def stop_name(req, session)
      return req.new_stop if req.new_stop.present?

      address = session == "PM" && req.dropoff_postal ? req.dropoff_address : req.address.presence || req.school_rider&.address
      address.to_s.sub(/,?\s*(Singapore|S)\s*\d{6}\s*\z/i, "").strip.presence || "New stop"
    end
  end
end
