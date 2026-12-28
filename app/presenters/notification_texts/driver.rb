# The Driver app's bell and push lines (driver_notifications). Written by DriverApp::RunNotifications, ConnectionRequests,
# BusChangeNotices::Deliver, ConvoyApp::Parents::Absences and DriverAccount (Welcome).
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

    # "today, 7:30 AM", "Thu 24 Dec, 7:30 AM"
    def at(run = p) = "#{day(run[:day])}, #{time(run[:at])}"
  end
end
