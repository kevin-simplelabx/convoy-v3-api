# On Shift / Off Shift of the signed-in driver (one flag for the person, whatever company is picked). Convoy OS does not show it.
module Api
  module V1
    module DriverApp
      class ShiftsController < BaseController
        # PUT /driver/shift { on: true|false, at } → { on, changed_at }
        # 422 code on_a_trip when going off during a trip. Same state again = no change; `at` older than the last change = ignored.
        def update
          on = ActiveModel::Type::Boolean.new.cast(params.require(:on))
          raise ::ApplicationService::Error.new("on must be true or false", details: { on: [ "is not true or false" ] }) if on.nil?

          render json: { data: ::DriverApp::Shift.set(account: current_account, on:, at: at, source: "manual") }
        end

        # POST /driver/shift/still_here { at } → { on } — the parked phone's heartbeat: no new position, the last place stands.
        def still_here
          ::DriverApp::Shift.still_here(current_account, at:, session_id: current_driver_jwt.driver_app_session_id)
          render json: { data: { on: current_account.on_shift } }
        end

        private

        def at
          given = params[:at].presence && Time.zone.iso8601(params[:at].to_s)
          [ given || Time.current, Time.current ].min
        rescue ArgumentError
          raise ::ApplicationService::Error.new("at must be an ISO 8601 time", details: { at: [ "is not a time" ] })
        end
      end
    end
  end
end
