# Sends a pending notice (decision Q3, 2026-12-15): as "sent" (a user: Send Now, Notify Now, Send on the page) or "auto"
# (Convoy: under 1 hour, or BusChangeNoticesJob 1 hour before). Inside the company's tenant. Returns the notice, or nil when it
# was no longer pending (another send or the job got there first: the row lock makes this safe to call twice).
#   driver   one bell line (run_changed) + push for each driver of the moved runs on the first date. Left out when the move was
#            made while that run was in the Drive tabs window (today / tomorrow, not started): Sync already told them.
#   riders   Corporate Shuttle: a Convoy App alert (bus_change_notice) + push to every rider with a live link whose Alert
#            Settings for the route are on with Bus Change ticked for a moved timing (and, for one date, that weekday), while
#            alerts are not paused. Never on a No Fixed Bus route (the audience has no riders).
#   parents  School Run students have no Convoy App link: recorded only (Plan's School Bus routes, V4-F3, will use the Families).
#   client   recorded only (no client channel yet; backlog).
# Before sending, the moved runs are checked: none still on the new bus = closed as not_sent (changed_again); all ended,
# cancelled or removed = not_sent (run_over). Nothing is told then.
module BusChangeNotices
  class Deliver < ApplicationService
    AS = %w[sent auto].freeze

    def initialize(notice:, as:, user: nil, now: Time.current)
      @notice = notice
      @as = as.to_s
      @user = user
      @now = now
    end

    def call
      raise ArgumentError, "as: #{@as}" unless AS.include?(@as)

      BusChangeNotice.transaction do
        @notice.lock!
        next unless @notice.pending?

        closed = closed_reason
        next close(closed) if closed

        drivers = tell_drivers
        accounts = tell_riders
        @notice.update!(status: @as, sent_at: @now, decided_by: @as == "sent" ? @user : nil, decided_at: @now, drivers_told: drivers, accounts_told: accounts)
        @notice
      end
    end

    private

    def runs
      @runs ||= if @notice.occurrence_ids.empty? then []
      else TripOccurrence.where(id: @notice.occurrence_ids, date: @notice.occurrence_date).includes(:trip_run, trip: :runs).to_a
      end
    end

    def live_runs = runs.reject { it.cancelled? || it.removed? || it.skipped? || it.ended_at || it.ends_at <= @now }

    def on_new_bus = live_runs.select { it.vehicle_id == @notice.to_vehicle_id }

    def closed_reason
      return nil if @notice.occurrence_ids.empty? # a Plan notice (V4-F3) has no run ids
      return "run_over" if live_runs.empty?

      "changed_again" if on_new_bus.empty?
    end

    def close(reason)
      @notice.update!(status: "not_sent", closed_reason: reason, decided_at: @now)
      @notice
    end

    def tell_drivers
      return 0 unless @notice.audience.include?("driver")

      first = on_new_bus.min_by(&:starts_at)
      return 0 if first.nil? || DriverApp::RunNotifications.window?(@notice.occurrence_date, first.starts_at, @notice.created_at)

      members = on_new_bus.filter_map { |o| o.driver_id ? { driver_id: o.driver_id } : (o.operator_driver_id && { operator_driver_id: o.operator_driver_id }) }.uniq
      members.each do |m|
        DriverNotification.create!(company_id: @notice.company_id, **m, kind: "run_changed", title: "Bus change", body: driver_body(first),
                                   occurrence_id: first.id, occurrence_date: first.date, vehicle_id: @notice.to_vehicle_id)
      end
      members.size
    end

    def driver_body(first)
      day = DriverApp::RunNotifications.when_text(first)
      "#{@notice.title} #{@notice.scope == 'later' ? 'from' : 'on'} #{day}: now on #{@notice.to_vehicle&.plate}#{was_text}."
    end

    def was_text = @notice.from_vehicle ? " (was #{@notice.from_vehicle.plate})" : ""

    def tell_riders
      trip = @notice.trip
      return 0 unless @notice.audience.include?("riders") && trip&.corporate_shuttle? && !trip.no_fixed_bus

      moved = on_new_bus
      run_ids = moved.filter_map(&:trip_run_id).uniq
      return 0 if run_ids.empty?

      rows = riders(trip, run_ids).map { |link| rider_row(link, trip, moved.min_by(&:starts_at)) }
      ConvoyApp::Alerts.write(rows)
    end

    # Live links of the trip's client whose Alert Settings for this route want bus changes on a moved timing.
    def riders(trip, run_ids)
      links = ClientRider.live.where(client_id: trip.client_id).to_a
      return [] if links.empty?

      accounts = AppAccount.where(id: links.map(&:app_account_id)).includes(:identities).index_by(&:id)
      saved = ShuttleAlertSetting.includes(:setting_runs).where(app_account_id: accounts.keys, trip_id: trip.id).index_by(&:app_account_id)
      usuals = ShuttleUsual.includes(:trip_run).where(app_account_id: accounts.keys, client_id: trip.client_id).index_by(&:app_account_id)
      today = Time.zone.today
      links.select do |link|
        account = accounts[link.app_account_id]
        next false unless account && ConvoyApp::Shuttles.email_live?(account, link, today) && ConvoyApp::Shuttles::AlertSettings.paused_until(account, today:).nil?

        setting = ConvoyApp::Shuttles::AlertSettings.effective(account, trip, ConvoyApp::Shuttles::UsualOf.new(usuals[account.id]), saved: saved[account.id])
        setting.enabled && setting.bus_change && setting.run_ids.intersect?(run_ids) &&
          (@notice.scope == "later" || setting.weekdays.include?(@notice.occurrence_date.wday))
      end
    end

    def rider_row(link, trip, first)
      when_text = "#{@notice.scope == 'later' ? 'From' : 'On'} #{trip.company.format_date(first.date)}, the #{first.start_time_hm} #{trip.title} shuttle"
      { app_account_id: link.app_account_id, company_id: @notice.company_id, kind: "bus_change_notice", title: "Bus change: #{@notice.to_vehicle.plate}",
        body: "#{when_text} runs on #{@notice.to_vehicle.plate}#{@notice.from_vehicle ? " instead of #{@notice.from_vehicle.plate}" : ''}.",
        trip_id: trip.id, occurrence_id: first.id, occurrence_date: first.date, target: "shuttle_route", target_id: link.id,
        banner_until: @notice.scope == "one" ? first.ends_at : nil, dedupe_key: "bus_notice:#{@notice.id}" }
    end
  end
end
