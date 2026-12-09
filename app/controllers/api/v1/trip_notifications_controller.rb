# The bell's Trips section: runs a driver started early with Start Trip Early (more than 60 min before Point 1) in the last
# 14 days, newest first, and how many are unseen by this user (since they last opened the bell). Information only: no action
# needed. Same permission as Ops Control. The office polls it with the bell (Convoy OS has no WebSocket yet).
module Api
  module V1
    class TripNotificationsController < BaseController
      WINDOW = 14.days
      LIMIT = 20

      before_action :set_preference

      # GET /trip_notifications
      def show
        authorize :ops_control, :index?
        runs = early_runs
        unseen = @pref.trips_seen_at ? runs.where("started_at > ?", @pref.trips_seen_at) : runs
        list = runs.includes(:client, :vehicle, :driver, :operator_driver, :trip, :school_route).limit(LIMIT).to_a
        render json: { data: list.map { item(it) }, meta: { unseen_count: unseen.count, seen_at: @pref.trips_seen_at } }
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

      def early_runs
        policy_scope(TripOccurrence).where(date: (Date.current - WINDOW.in_days.to_i)..Date.current)
                                    .where("early_min > ?", ::DriverApp::Drive::START_EARLY.in_minutes.to_i).order(started_at: :desc)
      end

      def item(occ)
        driver = occ.decorate.driver_info&.dig(:name)
        text = [ driver, "Started #{duration(occ.early_min)} early", "First pick-up #{occ.start_time_hm}", "No action needed" ].compact.join(". ")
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
