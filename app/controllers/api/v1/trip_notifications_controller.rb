# The bell's Trips section, newest first, in the last 14 days, and how many are unseen by this user (since they last opened the
# bell). Kinds: trip_started_early (a driver started with Start Trip Early, more than 60 min before Point 1), dry_run_results
# (a driver sent a dry run to the office, or added a note / photo after sending it), bus_change_pending ("Bus Changes to Tell":
# every pending Bus Change Notice, with Send and the time left; V4-E1) and bus_change_auto ("Sent automatically": notices Convoy
# sent by itself), attendant_not_boarded ("Left without the bus attendant", V8-D4: the driver answered Not Here; the line
# goes when the answer changes to On Board), route_change_not_seen (V9-D2: a change this user made starts
# tomorrow or today and the driver has not tapped Got It; from 5 PM the day before until Got It, Mark as Told or the start). meta.plan_requests_waiting = Plan changes waiting for this user's approval (V4-F3, Plan (n)). Same permission as Ops Control. The office polls it with the bell (Convoy OS has no WebSocket yet).
module Api
  module V1
    class TripNotificationsController < BaseController
      WINDOW = 14.days
      LIMIT = 20
      RESULT_AT = "GREATEST(trip_dry_runs.done_at, COALESCE(trip_dry_runs.results_updated_at, trip_dry_runs.done_at))".freeze

      before_action :set_preference

      # GET /trip_notifications
      def show
        authorize :ops_control, :index?
        runs = early_runs
        dry = dry_run_results
        pending = BusChangeNotice.listed.pending.order(:first_run_at)
        auto = BusChangeNotice.listed.where(status: "auto").where(sent_at: WINDOW.ago..).order(sent_at: :desc)
        seen = @pref.trips_seen_at
        left = not_boarded
        changes = RouteChanges::NotSeen.call(RouteChanges::NotSeen.of_user(current_user))
        unseen = changes.count { seen.nil? || it.since > seen } + (seen ? left.where("boarded_at > ?", seen) : left).count +
                 (seen ? runs.where("started_at > ?", seen) : runs).count + (seen ? dry.where("#{RESULT_AT} > ?", seen) : dry).count +
                 (seen ? pending.where("created_at > ?", seen) : pending).count + (seen ? auto.where("sent_at > ?", seen) : auto).count
        list = runs.includes(:client, :vehicle, :driver, :operator_driver, :trip, :school_route).limit(LIMIT).map { item(it) }
        list += dry_run_items(dry.limit(LIMIT))
        list += not_boarded_items(left.limit(LIMIT))
        list += (pending.limit(LIMIT).to_a + auto.limit(LIMIT).to_a).map { bus_change_item(it.decorate) }
        list += changes.map { route_change_item(it) }
        render json: { data: list.sort_by { it[:occurred_at] }.reverse.first(LIMIT), meta: { unseen_count: unseen, seen_at: seen, bus_changes_pending: pending.count,
                                                                                          plan_requests_waiting: FleetPlanRequest.pending.where(kind: FleetPlan.approver_kinds(current_user)).count } }
      end

      # PATCH /trip_notifications/seen — the bell was opened.
      def seen
        authorize :ops_control, :index?
        @pref.update!(trips_seen_at: Time.current)
        render json: { data: { seen_at: @pref.trips_seen_at } }
      end

      private

      def set_preference
        @pref = UserNotificationPreference.for(current_user)
        @pref.company ||= current_user.company || ActsAsTenant.current_tenant
      end

      # "St. Stephen's PM changes tomorrow": opens Route Changes (GET /route_changes/:id).
      def route_change_item(late)
        first = late.runs.first
        { id: "route_change-#{late.id}", kind: "route_change_not_seen", message: late.message, detail: [ "#{late.why}. Call the driver", late.client[:name] ].compact.join(" | "),
          client_name: late.client[:name], drivers: late.drivers, driver_name: late.drivers.first[:name], plate: first.vehicle&.plate,
          occurred_at: late.since, unseen: @pref.trips_seen_at.nil? || late.since > @pref.trips_seen_at, route_change_id: late.id, from: late.date,
          occurrence_id: first.id, date: first.date }
      end

      def early_runs
        policy_scope(TripOccurrence).where(date: (Date.current - WINDOW.in_days.to_i)..Date.current)
                                    .where("early_min > ?", ::DriverApp::Drive::START_EARLY.in_minutes.to_i).order(started_at: :desc)
      end

      # Bus attendant pick-ups the driver answered Not Here (boarded false) in the window (V8-D4).
      def not_boarded
        OccurrenceLegEvent.where(kind: "attendant_pickup", boarded: false, boarded_at: WINDOW.ago..).order(boarded_at: :desc)
      end

      def not_boarded_items(scope)
        events = scope.to_a
        return [] if events.empty?

        runs = policy_scope(TripOccurrence).where([ :id, :date ] => events.map { [ it.occurrence_id, it.occurrence_date ] })
                                           .includes(:vehicle, :driver, :operator_driver, :client, :school_route, trip: [], trip_revision: :attendant_pickup)
                                           .index_by { [ it.id, it.date ] }
        events.filter_map do |e|
          occ = runs[[ e.occurrence_id, e.occurrence_date ]] or next
          driver = occ.decorate.driver_info&.dig(:name)
          name = occ.trip&.attendant_pickup&.attendant_name || "The bus attendant"
          detail = [ driver, occ.vehicle&.plate, "#{name} was not on the bus at #{TimeText.at(e.boarded_at)}",
                     "Call the driver or the attendant" ].compact.join(". ")
          { id: "attendant_not_boarded-#{e.id}", kind: "attendant_not_boarded", message: "Left without the bus attendant | #{occ.decorate.title}",
            detail:, driver_name: driver, plate: occ.vehicle&.plate, attendant_name: name, occurred_at: e.boarded_at,
            unseen: @pref.trips_seen_at.nil? || e.boarded_at > @pref.trips_seen_at, occurrence_id: occ.id, date: occ.date }
        end
      end

      # Dry runs the driver has sent in the window (a later note or photo moves it up again).
      def dry_run_results
        TripDryRun.joins(:trip).merge(Trip.kept).where.not(done_at: nil).where("#{RESULT_AT} >= ?", WINDOW.ago).order(Arel.sql("#{RESULT_AT} DESC"))
      end

      def dry_run_items(scope)
        rows = scope.includes(:driver, :source_trip, trip: Trip.shape(:stops)).to_a
        ids = rows.map(&:id)
        photos = DryRunPhoto.where(trip_dry_run_id: ids).group(:trip_dry_run_id).count
        notes = DryRunStop.where(trip_dry_run_id: ids).where.not(note: nil).group(:trip_dry_run_id).count
        rows.map { dry_run_item(it, photos.fetch(it.id, 0), notes.fetch(it.id, 0)) }
      end

      def dry_run_item(dry, photos, notes)
        at = [ dry.done_at, dry.results_updated_at ].compact.max
        asked = dry.trip.stops.count(&:photo_asked)
        updated = dry.results_updated_at.present?
        text = [ dry.driver&.name, "Dry run done: #{photos} of #{asked} photos, #{notes} #{'note'.pluralize(notes)}",
                 ("Updated after it was sent" if updated), "Open Dry Runs to use the results" ].compact.join(". ")
        { id: "dry_run-#{dry.id}", kind: "dry_run_results", message: "Dry run | #{dry.source_trip&.title || dry.trip.title}", detail: text,
          driver_name: dry.driver&.name, photos_taken: photos, photos_asked: asked, notes_count: notes, updated_after_sent: updated,
          occurred_at: at, unseen: @pref.trips_seen_at.nil? || at > @pref.trips_seen_at, dry_run_id: dry.id, trip_id: dry.trip_id }
      end

      # Bus Changes to Tell (pending: Send / Don't Send, time left, Convoy sends it 1 hour before) or Sent automatically.
      def bus_change_item(notice)
        pending = notice.pending?
        at = pending ? notice.created_at : notice.sent_at
        detail = if pending
          left = notice.minutes_left
          [ notice.message, "Tell: #{notice.audience_text.downcase_first}", left && "Trip in #{duration([ left, 1 ].max)}",
            goes_out_text(notice) ].compact.join(". ")
        else
          "#{notice.message}. Told: #{notice.audience_text.downcase_first}"
        end
        { id: "bus_change-#{notice.id}", kind: pending ? "bus_change_pending" : "bus_change_auto",
          message: pending ? "Bus Changes to Tell | #{notice.title}" : "Sent automatically: #{notice.title}", detail:,
          occurred_at: at, unseen: @pref.trips_seen_at.nil? || at > @pref.trips_seen_at, bus_change_notice_id: notice.id, trip_id: notice.trip_id,
          source: notice.source, first_run_at: notice.first_run_at, minutes_left: notice.minutes_left, send_at: notice.send_at, auto_send_at: notice.auto_send_at, urgent: notice.urgent }
      end

      def goes_out_text(notice)
        return "Convoy sends it by itself at #{TimeText.at(notice.auto_send_at)}" unless notice.send_at

        at = notice.send_at.in_time_zone
        "Goes out #{ActsAsTenant.current_tenant.format_date(at.to_date)} #{TimeText.at(at)}"
      end

      def item(occ)
        driver = occ.decorate.driver_info&.dig(:name)
        text = [ driver, "Started #{duration(occ.early_min)} early", "First pick-up #{TimeText.hm(occ.start_time)}", "No action needed" ].compact.join(". ")
        { id: "trip_early-#{occ.id}", kind: "trip_started_early", message: "#{occ.vehicle&.plate || occ.trip_label} | #{occ.decorate.title}",
          detail: text, client_name: occ.client&.name, driver_name: driver, early_min: occ.early_min, first_pickup_at: occ.starts_at,
          occurred_at: occ.started_at, unseen: @pref.trips_seen_at.nil? || occ.started_at > @pref.trips_seen_at,
          occurrence_id: occ.id, date: occ.date }
      end

      # 75 -> "1h 15m", 120 -> "2h".
      def duration(minutes)
        h, m = minutes.divmod(60)
        [ ("#{h}h" if h.positive?), ("#{m}m" if m.positive?) ].compact.join(" ")
      end
    end
  end
end
