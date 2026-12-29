# Who hears about a route change: the drivers of its first runs, and the riders of a Corporate Shuttle or the parents of a
# School Bus route.
#   drivers      [[{ driver_id: } | { operator_driver_id: }, that driver's first run with the change], ...]
#   Parents of a School Run (route list names and numbers) have no Convoy App account linked: counted, never messaged
#   (decision 2026-12-16, as Bus Change Notices).
module RouteChanges
  class Audience
    def initialize(change, now: Time.current)
      @change = change
      @now = now
    end

    # The change's first date that still has runs: these runs, earliest first. Cancelled and finished ones are nobody's news. A date
    # past the horizon has no runs yet: those of the last date before it stand in (the regular drivers).
    def runs
      @runs ||= begin
        open = scope.where(date: @change.one_day ? @change.from_on : @change.from_on..).where("ends_at > ?", @now)
        open = open.where(trip_revision_id: @change.trip_now.trip_revision.id) if @change.trip
        date = open.minimum(:date)
        if date then open.where(date:).to_a
        elsif @change.from_on > Occurrences::Sync.horizon then last_known
        else []
        end.sort_by { [ it.starts_at, it.id ] }
      end
    end

    def drivers
      runs.group_by { RouteChanges.member_of(it) }.except(nil).transform_values(&:first).to_a
    end

    # The names shown to the office: "Ahmad bin Rahman".
    def driver_names = drivers.filter_map { |_, run| (run.driver || run.operator_driver)&.name }

    # The moment the first run with the change starts; before the trip's old date when a one-off moves to a later one.
    def before
      old = @change.trip && !@change.trip.recurring? && @change.base["date"]&.to_date
      return old.in_time_zone + (@change.base.dig("stops", 0, "time") || 0).minutes if old && old < @change.from_on

      runs.first&.starts_at&.then { it if it.to_date >= @change.from_on } || (@change.from_on.in_time_zone + start_of_day.minutes)
    end

    # The date people are told before.
    def before_date = before.to_date

    # Shuttle riders to alert: live staff links of the client whose alerts are on for this route (their Alert Settings, their usual
    # route, a pinned route), not paused. [ClientRider, ...]
    def riders
      trip = @change.trip
      links = ClientRider.live.where(client_id: trip.client_id).to_a
      return [] if links.empty?

      accounts = AppAccount.where(id: links.map(&:app_account_id)).includes(:identities).index_by(&:id)
      of_accounts = { app_account_id: accounts.keys }
      saved = ShuttleAlertSetting.includes(:setting_runs).where(trip_id: trip.id, **of_accounts).index_by(&:app_account_id)
      usuals = ShuttleUsual.includes(PointsAtTripLine::RUN).where(client_id: trip.client_id, **of_accounts).index_by(&:app_account_id)
      pinned = ShuttlePin.where(trip_id: trip.id, **of_accounts).pluck(:app_account_id).to_set
      links.select do |link|
        account = accounts[link.app_account_id]
        next false unless account && ConvoyApp::Shuttles.email_live?(account, link) && ConvoyApp::Shuttles::AlertSettings.paused_until(account).nil?

        ConvoyApp::Shuttles::AlertSettings.effective(account, trip, ConvoyApp::Shuttles::UsualOf.new(usuals[account.id]),
                                                     saved: saved[account.id], pinned: pinned.include?(account.id)).enabled
      end
    end

    # School Bus: the Families of these students (Convoy App), { rid => Kid }; not the family whose own request it is (they hear
    # about the request).
    def kids(rids)
      rids -= [ @change.bus_request&.school_rider&.rid ]
      school = @change.school_route.school
      ConvoyApp::Alerts.kids(rids.map { [ school.id, it ] }).transform_keys(&:last)
    end

    private

    def scope
      TripOccurrence.where(@change.trip ? { trip_id: @change.trip_id } : { school_route_id: @change.school_route_id })
                    .where(status: "scheduled", ended_at: nil).includes(:driver, :operator_driver)
    end

    def last_known
      runs = @change.trip ? scope : scope.unscope(where: :school_route_id).where(school_route_id: versions)
      date = runs.where(date: ..@change.from_on).maximum(:date)
      date ? runs.where(date:).to_a : []
    end

    # The route in every version of its plan: a plan split past the horizon is a copy with no runs yet.
    def versions
      route = @change.school_route
      SchoolRoute.joins(:plan).where(number: route.number, school_plans: { school_id: route.plan.school_id, session: route.plan.session, in_use: true }).select(:id)
    end

    def start_of_day = (@change.trip_now || @change.school_route).start_time || 0
  end
end
