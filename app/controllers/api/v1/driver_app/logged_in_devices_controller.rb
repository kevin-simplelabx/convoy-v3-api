# Account Security › Logged-in Devices: the phones where the driver's account is signed in, and Log Out of All Other
# Devices (they log in again with a code; their biometric log-in ends).
module Api
  module V1
    module DriverApp
      class LoggedInDevicesController < BaseController
        # GET /driver/sessions → this phone first, then the others by last active
        def index
          jwts = current_account.jwts.live.includes(:driver_phone).to_a
          jwts.sort_by! { |j| [ j.id == current_driver_jwt.id ? 0 : 1, -(j.last_used_at || j.created_at).to_f ] }
          render json: { data: jwts.map { |j| row(j) } }
        end

        # DELETE /driver/sessions/others → { signed_out }
        def destroy_others
          render json: { data: { signed_out: ::DriverApp::SignOutOthers.call(account: current_account, keep: current_driver_jwt) } }
        end

        private

        def row(jwt)
          { id: jwt.id, name: jwt.name || jwt.driver_phone&.name, platform: jwt.driver_phone&.platform, country: jwt.country,
            this_phone: jwt.id == current_driver_jwt.id, signed_in_at: jwt.created_at, last_active_at: jwt.last_used_at || jwt.created_at,
            sign_in_method: jwt.sign_in_method }
        end
      end
    end
  end
end
