# The phone's status message (V6-B1): shift, location problem and permissions, so the office sees the cause at once.
module Api
  module V1
    module DriverApp
      class StatusesController < BaseController
        # POST /driver/status { shift, loc: ok|perm|bg|svc|signal|saver, perm: { loc: precise|approximate|off, always, batt, notif }, at }
        # → { data: { recorded, shift } } — recorded false = an older message than the stored one, ignored.
        def create
          permitted = params.permit(:shift, :loc, :at, perm: %i[loc always batt notif])
          render json: { data: ::DriverApp::ReportStatus.call(jwt: current_driver_jwt, params: permitted) }
        end
      end
    end
  end
end
