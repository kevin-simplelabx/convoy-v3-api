# On Shift / Off Shift of the signed-in driver (one state for the person, whatever company is picked) and Account > Shift
# History (V5-A1). Convoy OS reads the same periods per driver (Api::V1::DriverShiftsController).
module Api
  module V1
    module DriverApp
      class ShiftsController < BaseController
        PHONE_SOURCES = %w[manual reminder].freeze
        DAYS = 14
        MAX_DAYS = 62

        # GET /driver/shifts?from=&to= (dates, default the last 14 days, 62 at most)
        # → { now { on, since }, days [{ date, periods [{ from, to | null, continues, continued }], total_minutes }] } — days with periods, newest first.
        def index
          to = date_param(:to) || Date.current
          from = date_param(:from) || (to - (DAYS - 1))
          raise ::ApplicationService::Error.new("from must be on or before to", details: { from: [ "is after to" ] }) if from > to
          raise ::ApplicationService::Error.new("Ask for #{MAX_DAYS} days at most", details: { from: [ "is too far back" ] }) if (to - from).to_i >= MAX_DAYS

          window = from.in_time_zone...(to + 1).in_time_zone
          periods = current_account.shifts.logged.where(started_at: ...window.end).where("ended_at IS NULL OR ended_at > ?", window.begin).to_a
          render json: { data: { now: ::DriverApp::Shift.state(current_account), days: ::Shifts::Days.new(periods, window:).call } }
        end

        # PUT /driver/shift { on: true|false, at, source: manual|reminder, event_id } → { on, since }
        # 422 code on_a_trip when going off during a trip. Same state again, `at` older than the last change or an event_id
        # already stored = no change (the phone's offline queue may send twice).
        def update
          on = ActiveModel::Type::Boolean.new.cast(params.require(:on))
          raise ::ApplicationService::Error.new("on must be true or false", details: { on: [ "is not true or false" ] }) if on.nil?

          render json: { data: ::DriverApp::Shift.set(account: current_account, on:, at:, source:, event_id: params[:event_id].presence&.to_s&.first(64),
                                                      company: current_membership&.company) }
        end

        # POST /driver/shift/still_here { at } → { on } — the parked phone's heartbeat: no new position, the last place stands.
        def still_here
          on = ::DriverApp::Shift.still_here(current_account, at:, session_id: current_driver_jwt.driver_app_session_id)
          render json: { data: { on: } }
        end

        private

        def at
          given = params[:at].presence && Time.zone.iso8601(params[:at].to_s)
          [ given || Time.current, Time.current ].min
        rescue ArgumentError
          raise ::ApplicationService::Error.new("at must be an ISO 8601 time", details: { at: [ "is not a time" ] })
        end

        def source
          value = params[:source].presence || "manual"
          return value if PHONE_SOURCES.include?(value)

          raise ::ApplicationService::Error.new("source must be manual or reminder", details: { source: [ "is not on the list" ] })
        end

        def date_param(key)
          params[key].presence && Date.iso8601(params[key].to_s)
        rescue Date::Error
          raise ::ApplicationService::Error.new("#{key} must be a date", details: { key => [ "is not a date" ] })
        end
      end
    end
  end
end
