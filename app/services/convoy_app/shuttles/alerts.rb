# The shuttle alerts of the Convoy App, written into the inbox (`app_notifications`) by a recurring job (ShuttleAlertsJob, every
# 5 minutes). Only change alerts exist, as in the HTML; Reminder, Running Late and Notices are saved settings only.
#   Bus change     1 hour before the bus reaches the rider's stop, with the bus as it stands then; once more at once if it
#                  changes again (the vehicle is in the key). A change made less than an hour before alerts at once. Never on a
#                  No Fixed Bus route, never for a relief driver alone, never for a run already covered by a sent Bus Change
#                  Notice on that bus (V4-E1: the office told riders already; BusChangeNotices::Deliver).
#   Cancelled      at once (runs of the next 14 days), with the next bus. Cancelled again after a restore: told again.
#   Back on        (V8-A4) at once, to a rider told a run was cancelled when it is restored (`shuttle_restored`), whatever the
#                  route's settings are now (they were told it was off).
#   No / changed   (V8-A4, Q21) the day before at 12:00 (public holiday, the client's day off, calendar Changed Times / Early /
#                  Late, a run moved for This Date Only or cancelled), for the whole route (not only the ticked timings), the
#                  usual route and pinned routes (AlertSettings pinned default). A change made after 12:00 the day before, or on
#                  the day, alerts at once (the day's change set is in the key, so a new change for the same day alerts again;
#                  today only while a changed run has not ended).
# For the timings and weekdays ticked in the route's Alert Settings (the default for the usual route), links that are accepted
# and not paused, while Pause Alerts is not set, never for runs that have ended. Each alert has a dedupe key, so a run of the job
# never repeats one.
module ConvoyApp
  module Shuttles
    class Alerts < ApplicationService
      BUS_LEAD = 1.hour
      DAY_BEFORE_AT = 12.hours

      def self.key(kind, occ)
        base = [ occ.trip_id, occ.date, occ.trip_run_id, occ.slot_no, occ.part ].join(":")
        kind == "bus" ? "shuttle:bus:#{base}:#{occ.vehicle_id}" : "shuttle:#{kind}:#{base}"
      end

      def self.day_key(trip_id, date, signature) = "shuttle:day:#{trip_id}:#{date}:#{signature}"

      # A run's part of a cancelled / restored key (trip:date:run:slot:part).
      def self.run_part(key) = key.split(":")[2, 5].join(":")

      # "Evening buses leave 2 hours earlier. The 07:30 bus is cancelled" (a direction whose buses all move the same), else
      # one line per bus ("The 18:15 bus leaves at 17:30"), or "3 buses have changed times" for more than two.
      def self.summary(time_changes)
        whole = time_changes.select { it[:minutes] }.map { "#{it[:name]} buses leave #{duration(it[:minutes].abs)} #{it[:minutes].negative? ? 'earlier' : 'later'}" }
        single = time_changes.flat_map { |d| (d[:minutes] ? [] : d[:runs].map { "The #{it[:usual_time]} bus leaves at #{it[:time]}" }) + d[:cancelled].map { "The #{it[:usual_time]} bus is cancelled" } }
        (whole + (single.size > 2 ? [ "#{single.size} buses have changed times" ] : single)).join(". ")
      end

      # 120 -> "2 hours", 90 -> "1 hour 30 min", 30 -> "30 min".
      def self.duration(minutes)
        h, m = minutes.divmod(60)
        [ (h.positive? ? "#{h} #{h == 1 ? 'hour' : 'hours'}" : nil), (m.positive? ? "#{m} min" : nil) ].compact.join(" ")
      end

      def initialize(now: Time.current)
        @now = now
      end

      # How many alerts were written.
      def call
        riders = ActsAsTenant.without_tenant { ClientRider.live.to_a }
        return 0 if riders.empty?

        accounts = AppAccount.where(id: riders.map(&:app_account_id).uniq).includes(:identities).index_by(&:id)
        Company.active.where(id: riders.map(&:company_id).uniq).sum do |company|
          Parents.within(company) { company_alerts(company, riders.select { it.company_id == company.id }, accounts) }
        end
      end

      private

      def company_alerts(company, riders, accounts)
        today = Time.zone.today
        riders = riders.select { live?(accounts[it.app_account_id], it, today) }
        return 0 if riders.empty?

        ids = riders.map(&:app_account_id)
        saved = ShuttleAlertSetting.includes(:setting_runs).where(app_account_id: ids).index_by { [ it.app_account_id, it.trip_id ] }
        usuals = ShuttleUsual.includes(:trip_run).where(app_account_id: ids).index_by { [ it.app_account_id, it.client_id ] }
        @bells = ShuttleStopBell.where(app_account_id: ids, on: true).pluck(:app_account_id, :trip_id, :direction, :trip_stop_id).group_by { it.first(3) }
        trips = Shuttles.trips_of(riders.map(&:client_id).uniq, today).to_a.group_by(&:client_id)
        @told = told(trips.values.flatten.map(&:id), today)
        pins = ShuttlePin.where(app_account_id: ids).pluck(:app_account_id, :trip_id).to_set
        @cycles = cycles(ids, company, today)
        @days = {}
        rows = riders.flat_map do |rider|
          usual = UsualOf.new(usuals[[ rider.app_account_id, rider.client_id ]])
          (trips[rider.client_id] || []).flat_map do |trip|
            setting = AlertSettings.effective(accounts[rider.app_account_id], trip, usual, saved: saved[[ rider.app_account_id, trip.id ]],
                                              pinned: pins.include?([ rider.app_account_id, trip.id ]))
            (setting.enabled ? rider_alerts(rider, company, trip, setting, usual, today) : []) + restored(rider, company, trip, today)
          end
        end
        return 0 if rows.empty?

        ConvoyApp::Alerts.write(rows)
      end

      def live?(account, rider, today) = Shuttles.email_live?(account, rider, today) && AlertSettings.paused_until(account, today:).nil?

      def days_of(trip, today) = @days[trip.id] ||= Days.new(trip, today, today + STRIP_DAYS - 1)

      def rider_alerts(rider, company, trip, setting, usual, today)
        days = days_of(trip, today)
        ctx = { rider:, company:, trip:, setting:, usual:, days:, today: }
        rows = []
        rows += cancelled(**ctx) if setting.bus_change
        rows += bus_changes(**ctx) if setting.bus_change
        rows += service_days(**ctx) if setting.service_days
        rows
      end

      # The timings the rider ticked, on weekdays they ride, for a date.
      def ticked(trip, setting, days, date)
        return [] unless setting.weekdays.include?(date.wday)

        days.runs_on(date).select { setting.run_ids.include?(it.trip_run_id) }.group_by(&:trip_run_id).map { |run_id, occs| [ trip.runs.find { it.id == run_id }, occs ] }
      end

      def cancelled(rider:, company:, trip:, setting:, usual:, days:, today:)
        (today...(today + STRIP_DAYS)).flat_map do |date|
          ticked(trip, setting, days, date).filter_map do |run, occs|
            next unless occs.all?(&:cancelled?) && occs.first.ends_at > @now

            first = occs.first
            row(rider, "shuttle_cancelled", "Shuttle cancelled", "#{trip.title} #{first.start_time_hm} on #{day_name(date, today)} was cancelled by #{company.name}.#{next_bus_text(days, trip, run, date)}",
                key: cancelled_key(rider, first), trip:, occ: first, company:)
          end
        end
      end

      def bus_changes(rider:, company:, trip:, setting:, usual:, days:, today:)
        (today..(today + 1)).flat_map do |date|
          ticked(trip, setting, days, date).flat_map do |run, occs|
            occs.filter_map do |occ|
              change = days.change(occ)
              next unless change&.dig(:kind) == "bus" && occ.ends_at > @now
              next if told?(occ)

              # Only worked out for a run whose bus changed (rare), once per rider and run.
              stop = rider_stop(rider, trip, run, usual, occs.first) or next
              alert_at = LiveMap.at_minute(occ, stop[:minute]) - BUS_LEAD
              next if @now < alert_at

              regular = vehicle(change[:regular_vehicle_id])
              body = "Look for #{occ.vehicle.plate} on the #{occ.start_time_hm} #{trip.title} shuttle #{day_name(date, today)}#{regular ? " instead of #{regular.plate}" : ''}. It reaches #{stop[:name]} at #{Clock.hm(stop[:minute])}."
              row(rider, "shuttle_bus_change", "Different bus", body, key: self.class.key("bus", occ), trip:, occ:, company:)
            end
          end
        end
      end

      # Tomorrow from 12:00 today; today at once (a change made after 12:00 yesterday or today).
      def service_days(rider:, company:, trip:, setting:, usual:, days:, today:)
        dates = [ today ]
        dates << today + 1 if @now >= today.in_time_zone + DAY_BEFORE_AT
        dates.filter_map { service_day(rider, company, trip, usual, days, today, it) if setting.weekdays.include?(it.wday) }
      end

      def service_day(rider, company, trip, usual, days, today, date)
        word = day_name(date, today)
        day = days.day(date)
        if day.state == "no_service" && days.occurrences[date]&.any?(&:skipped?)
          text = "No shuttle on #{trip.title} #{word} (#{day.reason})."
          text += " Service resumes #{day.resumes_on.strftime('%a %-d %b')}." if day.resumes_on
          row(rider, "shuttle_service_day", "No service #{word}", text, key: self.class.day_key(trip.id, date, "off"), trip:, occ: nil, company:,
                                                                         until_at: date.end_of_day)
        elsif day.time_changes.any?
          run_ids = day.time_changes.flat_map { |d| (d[:runs] + d[:cancelled]).pluck(:run_id) }
          changed = days.runs_on(date).select { run_ids.include?(it.trip_run_id) }
          return if changed.none? { it.ends_at > @now }

          title, body = changed_text(trip, day, usual, word)
          row(rider, "shuttle_service_day", title, body, key: self.class.day_key(trip.id, date, "chg-#{Digest::SHA1.hexdigest(day.time_changes.to_json)[0, 12]}"),
                                                         trip:, occ: changed.min_by(&:starts_at), company:, until_at: date.end_of_day)
        end
      end

      # The HTML's words (shChgAlerts / shDayOf): the rider's usual bus when it moves, else what changes on the route.
      def changed_text(trip, day, usual, word)
        mine = usual.trip_id == trip.id ? day.time_change_of(usual.run_id) : nil
        return [ "Your #{mine[:usual_time]} bus is cancelled #{word}", "#{trip.title}. #{word.capitalize} only." ] if mine&.dig(:cancelled)
        return [ "#{word.capitalize} your #{mine[:usual_time]} bus leaves at #{mine[:time]}", "#{trip.title}. #{word.capitalize} only." ] if mine

        [ "Shuttle times change #{word}", "#{trip.title}. #{self.class.summary(day.time_changes)}." ]
      end

      # Cancelled / restored alerts already sent for runs from today: { [account_id, run part] => [cancelled count, restored
      # count, cancelled alert (occurrence_id, occurrence_date, trip_id)] }. The n-th cancel after n restores has the key suffix ":n".
      def cycles(ids, company, today)
        rows = AppNotification.where(app_account_id: ids, company_id: company.id, kind: %w[shuttle_cancelled shuttle_restored], occurrence_date: today..)
                              .pluck(:app_account_id, :kind, :dedupe_key, :occurrence_id, :occurrence_date, :trip_id)
        rows.each_with_object(Hash.new { |h, k| h[k] = [ 0, 0, nil ] }) do |(account_id, kind, key, occ_id, date, trip_id), out|
          entry = out[[ account_id, self.class.run_part(key) ]]
          if kind == "shuttle_cancelled"
            entry[0] += 1
            entry[2] = [ occ_id, date, trip_id ]
          else
            entry[1] += 1
          end
        end
      end

      def cancelled_key(rider, occ)
        base = self.class.key("cancelled", occ)
        n = @cycles.fetch([ rider.app_account_id, self.class.run_part(base) ], [ 0, 0 ])[1]
        n.zero? ? base : "#{base}:#{n}"
      end

      # Back on: the rider was told the run was cancelled (more cancel alerts than restore alerts) and it runs again.
      def restored(rider, company, trip, today)
        @cycles.filter_map do |(account_id, part), (cancels, restores, told)|
          next unless account_id == rider.app_account_id && told && told[2] == trip.id && cancels > restores

          occ = days_of(trip, today).occurrences[told[1]]&.find { it.id == told[0] } or next
          occs = days_of(trip, today).runs_on(occ.date).select { it.trip_run_id == occ.trip_run_id }
          next if occs.empty? || occs.all?(&:cancelled?) || occs.none? { it.ends_at > @now }

          lead = occs.reject(&:cancelled?).min_by(&:starts_at)
          row(rider, "shuttle_restored", "Shuttle back on", "The #{lead.start_time_hm} #{trip.title} shuttle #{day_name(occ.date, today)} is back on.",
              key: "shuttle:restored:#{part}:#{restores}", trip:, occ: lead, company:)
        end
      end

      # Sent Bus Change Notices of these routes in force today / tomorrow: { trip_id => [[scope, effective_from, to_vehicle_id, occurrence_ids]] }.
      def told(trip_ids, today)
        sent = BusChangeNotice.sent.where(trip_id: trip_ids)
        sent.where(scope: "later", effective_from: ..(today + 1)).or(sent.where(scope: "one", effective_from: today..(today + 1)))
                       .pluck(:trip_id, :scope, :effective_from, :to_vehicle_id, :occurrence_ids).group_by(&:first).transform_values { it.map { |r| r.drop(1) } }
      end

      def told?(occ)
        (@told[occ.trip_id] || []).any? do |scope, from, vehicle_id, ids|
          vehicle_id == occ.vehicle_id && (scope == "later" ? from <= occ.date : ids.include?(occ.id))
        end
      end

      def vehicle(id) = (@vehicles ||= {}).fetch(id) { @vehicles[id] = id && Vehicle.find_by(id:) }

      # The usual boarding stop on this route and direction, else the first belled stop, else the first boarding stop.
      def rider_stop(rider, trip, run, usual, occ)
        key = [ rider.app_account_id, trip.id, run.id, occ.date ]
        (@stops ||= {}).fetch(key) { @stops[key] = find_stop(rider, trip, run.direction, usual, occ) }
      end

      def find_stop(rider, trip, direction, usual, occ)
        planned = Occurrences::Stops.planned(occ)
        stops = trip.stops_in(direction)
        belled = (@bells[[ rider.app_account_id, trip.id, direction ]] || []).map(&:last)
        index = stops.index { usual.stop_in?(trip, direction) && it.id == usual.stop_id } || stops.index { belled.include?(it.id) } ||
                planned.index { it[:use].in?(%w[pu both]) }
        index && planned[index][:planned_minute] && { name: planned[index][:name], minute: planned[index][:planned_minute] }
      end

      def next_bus_text(days, trip, run, date)
        direction_of = ->(o) { trip.runs.find { |r| r.id == o.trip_run_id }.direction }
        later = days.runs_on(date).select { |o| o.trip_run_id != run.id && !o.cancelled? && direction_of.(o) == run.direction && o.start_time > run.start_time }
        nxt = later.min_by(&:start_time)
        nxt ? " Next bus #{nxt.start_time_hm} from #{trip.stops_in(run.direction).first.name_in(run.direction)}." : " No more buses that #{run.direction == 1 ? 'morning' : 'evening'}."
      end

      def day_name(date, today) = date == today ? "today" : (date == today + 1 ? "tomorrow" : date.strftime("%a %-d %b"))

      # Tap opens the route; the alert stays on Home until the run ends (a day alert: until the end of that day).
      def row(rider, kind, title, body, key:, trip:, occ:, company:, until_at: nil)
        { app_account_id: rider.app_account_id, company_id: company.id, kind:, title:, body:, trip_id: trip.id, occurrence_id: occ&.id,
          occurrence_date: occ&.date, dedupe_key: key, target: "shuttle_route", target_id: rider.id, banner_until: until_at || occ&.ends_at }
      end
    end
  end
end
