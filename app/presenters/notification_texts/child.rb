# The signed-in child's bell and push lines (child_notifications). Written by ConvoyApp::Alerts::Children / ChildComingUp.
# change_today and coming_up carry the sentence the child's Home shows (ConvoyApp::SchoolLeg, Child::Home; no times in them).
module NotificationTexts
  class Child < Base
    def near = [ "Your bus is #{p[:minutes]} min away", "Get ready at #{p[:stop]}. Look for #{bus}." ]
    def at_stop = [ "Your bus is at your stop", "Get on at #{p[:stop]}. Look for #{bus}." ]

    def late
      [ "Your bus is running #{p[:minutes]} min late", "New #{p[:session] == 'am' ? 'pick-up' : 'drop-off'} time about #{time(p[:at])}." ]
    end

    def change_today = [ "Bus change today", p[:text] ]
    def coming_up = [ "Coming up: #{p[:when].downcase}", "#{p[:title]}: #{p[:big]}. #{p[:sub]}" ]
    def notice = [ "Notice from #{p[:company]}", p[:text] ]

    # parent: null = the office set it after a call.
    def parent_ok
      return [ "Your parent said OK", "No afternoon bus for you today. The bus company has been told." ] unless p[:parent]

      [ "#{p[:parent]} said OK", "No afternoon bus for you today. #{p[:parent]} told the bus." ]
    end

    private

    def bus = [ "Route #{p[:route]}", p[:plate] ].compact.join(", ")
  end
end
