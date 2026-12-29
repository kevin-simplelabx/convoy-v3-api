# The Convoy App's Alerts tab, Home banners and push lines (app_notifications). Written by ConvoyApp::Alerts::*,
# Shuttles::Alerts, BusChangeNotices::Deliver, RouteChanges::Tell, ChildLogin::SignIn, Child::AskParent, Parents::Absences / ReportIssue.
# request_update carries the badge and line of Application Status (Parents::Present; no times in them).
module NotificationTexts
  class App < Base
    # --- School Bus
    def school_started = [ "Morning trip started", "Bus #{plate} left on #{p[:route]}." ]

    def school_near
      [ "Bus #{plate} is #{p[:minutes]} min from #{p[:stop]}", "The map is open now. Track the bus until #{p[:child]} is on board." ]
    end

    def school_late
      what = p[:session] == "am" ? "pick-up" : "drop-off"
      [ "Bus #{plate} running #{p[:minutes]} min late",
        p[:at] ? "New #{what} ETA #{time(p[:at])} at #{p[:stop]}." : "The #{what} at #{p[:stop]} is later than usual." ]
    end

    def school_bus_change
      relief = ", with a relief driver, #{p[:relief]}" if p[:relief]
      [ "Different bus for #{p[:child]} today",
        "Today #{p[:plate]} instead of #{p[:was]}#{relief}. #{p[:session] == 'am' ? 'Pick-up' : 'Drop-off'} time is the same." ]
    end

    # not_usual: point | stop when the child was ticked at another point than their own.
    def school_boarded = [ "#{p[:child]} boarded", "Boarded #{"Bus #{p[:plate]} " if p[:plate]}at #{place}." ]

    def school_alighted
      words = p[:not_usual] ? "Got off at" : { "am" => "Arrived at", "pm" => "Dropped off at" }.fetch(p[:session])
      [ "#{p[:child]} alighted", "#{words} #{place}." ]
    end

    def company_notice = [ "Notice from #{p[:company]}", p[:text] ]
    def trip_notice = [ "Notice | #{p[:trip]}", p[:text] ]
    def absence_recorded = [ "Bus not required recorded", "#{p[:child]}, #{ConvoyApp::Parents::Absences.join(p[:dates].map(&:to_date))}. #{p[:reason]}." ]

    def issue_reported
      [ "Issue reported | #{p[:code]}", "#{p[:category]} | #{p[:child]} | #{p[:trip]}. #{p[:company]} replies within 1 working day." ]
    end

    def bill_issued
      due = p[:due] && "due #{p[:due].to_date.strftime('%-d %b')}"
      [ "Invoice #{p[:number]} issued", "#{[ p[:period], money(p[:total]), due ].compact.join(' | ')}." ]
    end

    def request_update = [ "#{p[:child]} | #{p[:badge]}", p[:line] ]

    # --- Child Login
    def child_signed_in
      by = p[:by_you] ? "your code" : "#{p[:by] || 'a parent'}'s code"
      moved = " #{p[:child]} is now signed out on #{phone(p[:moved_from])}." if p[:moved_from]
      [ "#{p[:child]} signed in", "Child Login on #{phone(p[:device])}, by scanning #{by}.#{moved} Sign out from Household any time." ]
    end

    def child_signed_out
      [ "#{p[:child]} signed out",
        "Another Child Login code was used on #{phone(p[:device])}, so #{p[:child]} is no longer signed in there. " \
        "Let #{p[:child]} sign in again from Household if this was not expected." ]
    end

    def child_skip_request
      [ "#{p[:child]} asked to skip the afternoon bus today",
        "Reason: #{p[:reason]}. To confirm, set Bus Not Required for #{p[:child]} this afternoon (before the bus leaves school at #{time(p[:leaves_at])})." ]
    end

    # --- Bookings
    def booking_confirmed
      [ "#{p[:number]} confirmed by #{p[:company]}",
        "The trip on #{short_date(p[:date])} is confirmed. Bus and driver details show in the booking from the day before." ]
    end

    def booking_changed
      [ "Changes to #{[ p[:number], p[:title] ].compact.join(' ')}", "#{p[:company]} changed the booking. Accept the changes or tell them why you can't." ]
    end

    def booking_declined = [ "#{p[:number]} declined", "#{p[:company]} declined the trip on #{short_date(p[:date])}#{because}." ]

    def booking_cancelled
      fee = " (cancellation fee #{money(p[:fee])})" if p[:fee]
      [ "Cancellation confirmed | #{p[:number]}", "#{p[:company]} cancelled #{cancelled_part}#{fee}." ]
    end

    def booking_cancel_declined = [ "Cancellation not accepted | #{p[:number]}", "#{p[:company]} kept #{cancelled_part}#{because}." ]

    # --- Invitations
    def invite_employer = [ "#{p[:client]} added you to its staff shuttle", "Matched by your work email #{p[:email]}." ]
    def invite_bookings = [ "#{p[:client]} invited you to book buses", "Matched by your work email #{p[:email]}." ]
    def invite_family = [ "#{p[:by]} invited you to the #{p[:family]}", "Accept to share the Family's children, school bus and fees." ]

    # --- Shuttles
    def shuttle_cancelled
      following = p[:next_at] ? "Next bus #{time(p[:next_at])} from #{p[:next_stop]}." : "No more buses that #{p[:direction] == 1 ? 'morning' : 'evening'}."
      [ "Shuttle cancelled", "#{p[:trip]} #{time(p[:at])} on #{day} was cancelled by #{p[:company]}. #{following}" ]
    end

    def shuttle_restored = [ "Shuttle back on", "The #{time(p[:at])} #{p[:trip]} shuttle #{day} is back on." ]

    def shuttle_bus_change
      [ "Different bus", "Look for #{p[:plate]} on the #{time(p[:at])} #{p[:trip]} shuttle #{day}#{instead}. It reaches #{p[:stop]} at #{time(p[:stop_at])}." ]
    end

    def shuttle_no_service
      resumes = " Service resumes #{short_date(p[:resumes_on])}." if p[:resumes_on]
      [ "No service #{day}", "No shuttle on #{p[:trip]} #{day} (#{p[:reason]}).#{resumes}" ]
    end

    # The rider's usual bus: cancelled, or at another time (the prototype's words).
    def shuttle_usual_cancelled = [ "Your #{time(p[:was])} bus is cancelled #{day}", only_that_day ]
    def shuttle_usual_moved = [ "#{day.capitalize} your #{time(p[:was])} bus leaves at #{time(p[:at])}", only_that_day ]
    def shuttle_times_changed = [ "Shuttle times change #{day}", "#{p[:trip]}. #{time_changes}." ]

    # Bus Change Notice from the office: one line for every change that concerns the rider.
    def bus_changes
      texts = p[:changes].map do |c|
        "#{c[:scope] == 'later' ? 'From' : 'On'} #{company_date(c[:date])}, the #{time(c[:at])} #{c[:trip]} shuttle runs on #{c[:plate]}#{instead(c)}."
      end
      [ texts.one? ? "Bus change: #{p[:changes].first[:plate]}" : "#{texts.size} bus changes", lines(texts) ]
    end

    # Route change (V9-R3) told to shuttle riders: every line of what changes.
    def shuttle_route_changed
      first = p[:changes].first
      title = p[:changes].one? ? "#{first[:trip]} changes #{from(first)}" : "#{p[:changes].size} shuttle changes"
      texts = p[:changes].flat_map do |c|
        list = RouteChangeText.lines(c[:items], @time_format).map { "#{it[:text]}#{" (was #{it[:was]})" if it[:was]}: #{it[:note]}." }
        p[:changes].one? ? list : list.map { "#{c[:trip]} #{from(c)}: #{it}" }
      end
      [ title, lines(texts) ]
    end

    # To the parents of a School Bus child: their own child's time and stop only.
    def school_route_changed
      first = p[:changes].first
      title = p[:changes].one? ? "#{first[:child]}'s bus changes #{from(first)}" : "School bus changes"
      [ title, lines(p[:changes].map { school_line(it) }) ]
    end

    private

    def from(change) = "#{change[:one_day] ? 'on' : 'from'} #{short_date(change[:from])}"

    # "From Mon 4 Jan, Ethan is picked up at 6:40 AM (was 6:45 AM) at Blk 12 (was Blk 9)."
    def school_line(c)
      verb = c[:session] == "am" ? "is picked up" : "is dropped off"
      at = c[:at] && " at #{time(c[:at])}#{" (was #{time(c[:was])})" if c[:was]}"
      stop = " at #{c[:stop]}#{" (was #{c[:was_stop]})" if c[:was_stop]}"
      "#{from(c).upcase_first}, #{c[:child]} #{verb}#{at}#{stop}#{", on #{c[:route]}" if c[:new]}."
    end

    def plate = p[:plate] || "on the route"
    def place = "#{p[:place]}#{" (not the usual #{p[:not_usual]})" if p[:not_usual]}"
    def because = (": #{p[:reason]}" if p[:reason])
    def instead(change = p) = (" instead of #{change[:was]}" if change[:was])
    def only_that_day = "#{p[:trip]}. #{day.capitalize} only."
    def phone(name) = ConvoyApp::ChildLogin.with_article(name)

    def cancelled_part
      case p[:scope]
      when "trip" then "the trip on #{short_date(p[:date])}"
      when "day" then short_date(p[:date])
      else "the booking"
      end
    end

    # "Evening buses leave 2 hours earlier. The 7:30 AM bus is cancelled" (a direction whose buses all move the same), else
    # one line per bus ("The 6:15 PM bus leaves at 5:30 PM"), or "3 buses have changed times" for more than two.
    def time_changes
      changes = p[:changes]
      whole = changes.select { it[:minutes] }.map { "#{it[:name]} buses leave #{duration(it[:minutes].abs)} #{it[:minutes].negative? ? 'earlier' : 'later'}" }
      single = changes.flat_map do |d|
        (d[:minutes] ? [] : d[:runs].map { "The #{time(it[:usual_time])} bus leaves at #{time(it[:time])}" }) +
          d[:cancelled].map { "The #{time(it[:usual_time])} bus is cancelled" }
      end
      (whole + (single.size > 2 ? [ "#{single.size} buses have changed times" ] : single)).join(". ")
    end

    # 120 -> "2 hours", 90 -> "1 hour 30 min", 30 -> "30 min".
    def duration(minutes)
      h, m = minutes.divmod(60)
      [ (h.positive? ? "#{h} #{h == 1 ? 'hour' : 'hours'}" : nil), (m.positive? ? "#{m} min" : nil) ].compact.join(" ")
    end
  end
end
