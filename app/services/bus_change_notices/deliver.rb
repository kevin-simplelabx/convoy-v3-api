# Sends notices (decision Q3, 2026-12-15; grouped V7-B1): as "sent" (By Admin: Send Now, Notify Now, Send on the page, and
# Send Later at its hour) or "auto" (Keep Pending, 1 hour before). `as` nil = worked out per notice (the job). Inside the
# company's tenant. Returns the notices it sent or closed; one already decided is left out (another send or the job got there
# first: the row locks make this safe to call twice). `resend` also takes Don't Send ones whose first run has not started.
# One message per person per call, listing every change, opening the earliest run:
#   driver   bell line (run_changed) + push for each driver of the moved runs on the first date. A change is left out when the
#            move was made while that run was in the Drive tabs window (today / tomorrow, not started): Sync already told them.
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
    MAX_LINES = 5

    # One notice and its runs still on the new bus, earliest first.
    Change = Data.define(:notice, :runs) do
      def first = runs.first
    end

    def initialize(ids:, as: nil, user: nil, resend: false, now: Time.current)
      @ids = ids
      @as = as&.to_s
      @user = user
      @resend = resend
      @now = now
    end

    def call
      raise ArgumentError, "as: #{@as}" if @as && !AS.include?(@as)
      return [] if @ids.empty?

      BusChangeNotice.transaction do
        notices = BusChangeNotice.where(id: @ids).order(:id).lock.includes(:trip, :from_vehicle, :to_vehicle).to_a
        notices.select! { @resend ? it.sendable?(@now) : it.pending? }
        changes = open_changes(notices)
        drivers = tell_drivers(changes.sort_by { sort_key(it) })
        accounts = tell_riders(changes.sort_by { sort_key(it) })
        changes.each { |c| mark_sent(c.notice, drivers.fetch(c.notice.id, 0), accounts.fetch(c.notice.id, 0)) }
        notices
      end
    end

    private

    def mark_sent(notice, drivers, accounts)
      as = @as || (notice.send_at && notice.send_at <= @now ? "sent" : "auto")
      notice.update!(status: as, sent_at: @now, decided_by_id: as == "sent" ? (@user&.id || notice.created_by_id) : nil, decided_at: @now,
                     closed_reason: nil, drivers_told: drivers, accounts_told: accounts)
    end

    # Closes the stale ones and returns a Change for each of the others.
    def open_changes(notices)
      all = runs_of(notices)
      notices.filter_map do |notice|
        runs = notice.occurrence_ids.filter_map { all[[ it, notice.occurrence_date ]] }
        live = runs.reject { it.cancelled? || it.removed? || it.skipped? || it.ended?(@now) }
        on_new_bus = live.select { it.vehicle_id == notice.to_vehicle_id }.sort_by(&:starts_at)
        # A Plan notice past the horizon (V4-F3) has no run ids.
        reason = if notice.occurrence_ids.empty? then nil
        elsif live.empty? then "run_over"
        elsif on_new_bus.empty? then "changed_again"
        end
        next Change.new(notice:, runs: on_new_bus) unless reason

        notice.update!(status: "not_sent", closed_reason: reason, send_at: nil, decided_at: @now)
        nil
      end
    end

    def runs_of(notices)
      ids = notices.flat_map(&:occurrence_ids)
      return {} if ids.empty?

      TripOccurrence.where(id: ids, date: notices.filter_map(&:occurrence_date).uniq).includes(:trip_run, trip: :runs).index_by { [ it.id, it.date ] }
    end

    def sort_key(change) = [ change.notice.first_run_at, change.notice.id ]

    # { notice_id => drivers told }
    def tell_drivers(changes)
      told = {}
      people = {}
      changes.each do |change|
        notice, first = change.notice, change.first
        next unless notice.audience.include?("driver") && first && !DriverApp::RunNotifications.window?(notice.occurrence_date, first.starts_at, notice.created_at)

        members = change.runs.filter_map { |o| o.driver_id ? { driver_id: o.driver_id } : (o.operator_driver_id && { operator_driver_id: o.operator_driver_id }) }.uniq
        told[notice.id] = members.size
        members.each { (people[it] ||= []) << change }
      end
      people.each { |member, list| notify_driver(member, list) }
      told
    end

    def notify_driver(member, list)
      notice, first = list.first.notice, list.first.first
      DriverNotification.create!(company_id: notice.company_id, **member, kind: "run_changed", title: title_for(list, "Bus change"),
                                 body: lines(list.map { driver_body(it) }), occurrence_id: first.id, occurrence_date: first.date, vehicle_id: notice.to_vehicle_id)
    end

    def title_for(list, single) = list.one? ? single : "#{list.size} bus changes"

    def lines(texts)
      more = texts.size - MAX_LINES
      (texts.first(MAX_LINES) + [ ("and #{more} more" if more.positive?) ]).compact.join("\n")
    end

    def driver_body(change)
      notice = change.notice
      day = DriverApp::RunNotifications.when_text(change.first)
      was = notice.from_vehicle ? " (was #{notice.from_vehicle.plate})" : ""
      "#{notice.title} #{notice.scope == 'later' ? 'from' : 'on'} #{day}: now on #{notice.to_vehicle&.plate}#{was}."
    end

    # { notice_id => accounts told }
    def tell_riders(changes)
      told = {}
      people = {}
      changes.each do |change|
        notice = change.notice
        trip = notice.trip
        next unless notice.audience.include?("riders") && trip&.corporate_shuttle? && !trip.no_fixed_bus

        run_ids = change.runs.filter_map(&:trip_run_id).uniq
        next if run_ids.empty?

        links = riders(notice, trip, run_ids)
        told[notice.id] = links.size
        links.each { (people[it.app_account_id] ||= []) << [ change, it ] }
      end
      ConvoyApp::Alerts.write(people.values.map { rider_row(it) }) if people.any?
      told
    end

    # Live links of the trip's client whose Alert Settings for this route want bus changes on a moved timing.
    def riders(notice, trip, run_ids)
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
          (notice.scope == "later" || setting.weekdays.include?(notice.occurrence_date.wday))
      end
    end

    # One rider's row for the changes [[Change, ClientRider]] that concern them, earliest first.
    def rider_row(list)
      change, link = list.first
      notice, first = change.notice, change.first
      ids = list.map { |c, _| c.notice.id }
      ends = list.map { |c, _| c.first.ends_at if c.notice.scope == "one" }
      { app_account_id: link.app_account_id, company_id: notice.company_id, kind: "bus_change_notice",
        title: title_for(list, "Bus change: #{notice.to_vehicle.plate}"), body: lines(list.map { |c, _| rider_body(c) }),
        trip_id: notice.trip_id, occurrence_id: first.id, occurrence_date: first.date, target: "shuttle_route", target_id: link.id,
        banner_until: (ends.max if ends.all?),
        dedupe_key: list.one? ? "bus_notice:#{notice.id}" : "bus_notices:#{Digest::SHA1.hexdigest(ids.sort.join(','))}" }
    end

    def rider_body(change)
      notice, first, trip = change.notice, change.first, change.notice.trip
      when_text = "#{notice.scope == 'later' ? 'From' : 'On'} #{trip.company.format_date(first.date)}, the #{first.start_time_hm} #{trip.title} shuttle"
      "#{when_text} runs on #{notice.to_vehicle.plate}#{notice.from_vehicle ? " instead of #{notice.from_vehicle.plate}" : ''}."
    end
  end
end
