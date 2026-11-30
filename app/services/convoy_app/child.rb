# Convoy App child mode (WIP D3a; Child Login = D2): what a signed-in child sees on their own phone, only about their own
# School Bus. Design: .notes/domains/convoy-app.md § Child next leg.
#   Leg            one am / pm leg of the child on one bus day (status, ETA, bus, crew, change); Leg.upcoming = the next ones
#   Home           Home tab: the next leg, Coming up, After school, help line, unread count
#   Stops          My Stops: home stop + the school bus bay
#   Account        Account tab: the parents, who signed the child in, the two notification switches, quiet time
#   Notifications  the bell: 7 days, Today / Earlier, read all
# The child's rider is found through the Family (FamilyRider.dependant_id) and read inside its company and time zone.
module ConvoyApp
  module Child
    # The child's School Bus rider: the company and the Family's rider row, or nil when the child does not ride.
    Rider = Data.define(:company, :family_rider)

    QUIET_FROM = 21 * 60
    QUIET_LEAD = 45
    QUIET_DEFAULT_PICKUP = 6 * 60 + 45 # no morning bus → quiet until 06:00

    module_function

    def rider(dependant)
      Parents.companies(dependant.household).each do |company|
        fr = Parents.within(company) { FamilyRider.includes(school: :company).where(dependant_id: dependant.id).order(:id).first }
        return Rider.new(company:, family_rider: fr) if fr
      end
      nil
    end

    # Runs the block with the child's Ride (inside the company), or returns nil when the child does not ride.
    def with_ride(dependant)
      r = rider(dependant) or return
      Parents.within(r.company) do
        ride = Parents::Ride.new(dependant, r.family_rider)
        ride.present? ? yield(ride, r.company) : nil
      end
    end

    # Quiet time (pop-ups without sound): 21:00 until 45 minutes before the child's next morning pick-up.
    # { from: minutes, to: minutes } of the day.
    def quiet_window(pickup_minutes)
      { from: QUIET_FROM, to: ((pickup_minutes || QUIET_DEFAULT_PICKUP) - QUIET_LEAD) % 1440 }
    end

    def quiet?(window, time)
      m = (time.hour * 60) + time.min
      m >= window[:from] || m < window[:to]
    end

    def hm(minutes) = format("%02d:%02d", minutes / 60, minutes % 60)

    # The adults who may sign the child out (Your Family on Account, the help line, Ask My Parent).
    def parents(dependant) = ChildLogin.managers(dependant)

    def first_names(members) = members.map { it.app_account.first_name }.compact_blank

    def and_list(names) = names.size > 1 ? "#{names[0..-2].join(', ')} and #{names.last}" : names.first.to_s
  end
end
