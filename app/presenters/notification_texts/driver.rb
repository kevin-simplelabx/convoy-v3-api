# The Driver app's bell and push lines (driver_notifications). Written by DriverApp::RunNotifications, ConnectionRequests,
# BusChangeNotices::Deliver, RouteChanges::Tell / SendDue, ConvoyApp::Parents::Absences and DriverAccount (Welcome).
module NotificationTexts
  class Driver < Base
    def run_assigned = [ "New trip assigned", "#{p[:trip]} on #{at}. Open it to see the stops." ]

    # A recurring trip: one line for the whole series.
    def series_assigned
      first = "#{p[:date].to_date.strftime('%a')} #{company_date(p[:date])}"
      repeat = { days: p[:days], until: p[:until]&.to_date }
      [ "New recurring trip", "#{p[:trip]}. First trip #{first}, #{time(p[:at])}. #{DriverApp::Runs.repeat_text(repeat, @company.call)}." ]
    end

    def run_unassigned = [ "Trip given to another driver", "#{p[:trip]} on #{at} is now driven by another driver." ]
    def run_removed = [ "Trip removed", "#{p[:trip]} on #{at} is no longer planned." ]
    def run_new_bus = [ "Trip changed", "#{p[:trip]} on #{at} is now on #{p[:plate]}." ]
    def run_new_time = [ "Trip changed", "#{p[:trip]} on #{at} now starts at #{time(p[:at])}." ]
    def trip_cancelled = [ "Trip cancelled", "#{p[:trip]} #{at} was cancelled." ]
    def trip_restored = [ "Trip back on", "#{p[:trip]} #{at} is back on." ]

    # This Date Only; why = the note saved when it was sent.
    def time_changed
      [ "Time changed: #{short_date(p[:date])}",
        "#{p[:trip]} now starts at #{time(p[:at])} instead of #{time(p[:was])}.#{" Why: #{p[:why]}" if p[:why]}" ]
    end

    # at: null = from the start of the day.
    def vehicle_assigned
      [ "Vehicle assigned: #{p[:plate]}",
        "From #{[ time(p[:at]), day ].compact.join(' ')}. Take it over before your first trip: walk around it, check it and take the photos the app asks for." ]
    end

    def bus_changes
      texts = p[:changes].map do |c|
        "#{c[:trip]} #{c[:scope] == 'later' ? 'from' : 'on'} #{at(c)}: now on #{c[:plate]}#{" (was #{c[:was]})" if c[:was]}."
      end
      [ texts.one? ? "Bus change" : "#{texts.size} bus changes", lines(texts) ]
    end

    # Edit Trip, a School Bus request or plan (V9-R3): what changes on the route and from when. Never why a student leaves.
    def route_changed
      one = p[:changes].one?
      [ one ? "#{p[:changes].first[:trip]} changes #{from(p[:changes].first)}" : "#{p[:changes].size} route changes", lines(p[:changes].map { route_line(it, name: !one) }) ]
    end

    # The bus is on the way: a point still ahead moved, is new or has a new time ("Next stop moved", "Point 5 moved").
    def route_changed_now
      first = p[:stops].first
      where = first[:next] ? "Next stop" : "Point #{first[:number]}"
      title = { "moved" => "#{where} moved", "time" => "#{where}, new time", "added" => first[:next] ? "New next stop" : "New stop, Point #{first[:number]}" }.fetch(first[:kind])
      other = RouteChangeText.summary(p[:other])
      [ title, [ lines(p[:stops].map { stop_line(it, name: p[:stops].many?) }), ("Also: #{other.downcase_first}." if other.present?) ].compact.join("\n") ]
    end

    # The evening before, not seen yet.
    def route_reminder = [ "Changes start tomorrow", lines(p[:changes].map { route_line(it, name: true) }) ]

    def bus_not_required
      [ "Passenger change", "#{p[:child]} does not need the bus on #{p[:trip]} today, #{time(p[:at])} (Bus Not Required from the parent)." ]
    end

    def connection_request = [ REQUEST, "#{"#{p[:from]} from " if p[:from]}#{p[:company]} wants to connect with you as a driver." ]

    def connection_accepted
      [ REQUEST, "You accepted. You are now connected as a driver for #{p[:company]}. Your trips will show on Drive once they assign you." ]
    end

    def connection_declined = [ REQUEST, "You declined this request." ]
    def connection_expired = [ REQUEST, "This request was automatically declined after #{p[:hours]} hours without response." ]

    def welcome
      [ "Welcome to Convoy", "You are all set. Transport companies connect with you using your mobile number, and their requests show here." ]
    end

    REQUEST = "Connection request".freeze
    private_constant :REQUEST

    private

    def from(change) = "#{change[:one_day] ? 'on' : 'from'} #{short_date(change[:from])}"

    # "Blk 63 Chai Chee Rd, 110 m from Blk 61 Chai Chee Rd.", "MBC, now 7:04 AM (was 7:00 AM)."
    def stop_line(stop, name:)
      text = case stop[:kind]
      when "moved" then ", #{stop[:metres].to_i.positive? ? "#{stop[:metres]} m from" : 'was'} #{stop[:was][:name]}"
      when "time" then ", now #{time(stop[:at])} (was #{time(stop[:was_at])})"
      else stop[:at] ? ", #{time(stop[:at])}" : ""
      end
      "#{"Point #{stop[:number]}: " if name}#{stop[:name]}#{text}."
    end

    # "Start 7:10 AM (was 7:15 AM). 1 new student, 1 stop moved."
    def route_line(change, name:)
      items = change[:items]
      start = items.find { %w[time date].include?(it[:kind]) && it.dig(:params, :stop).nil? }
      first = start && RouteChangeText.new(start[:kind], start[:params], @time_format).call.then { "#{it[:text]} (was #{it[:was]})" }
      rest = RouteChangeText.summary(items - [ start ])
      parts = [ first, rest.presence ].compact.map { "#{it}." }.join(" ")
      name ? "#{change[:trip]} #{from(change)}: #{parts}" : parts
    end

    # "today, 7:30 AM", "Thu 24 Dec, 7:30 AM"
    def at(run = p) = "#{day(run[:day])}, #{time(run[:at])}"
  end
end
