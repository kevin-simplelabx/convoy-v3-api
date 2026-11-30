# Convoy Driver app › Account › My Earnings: an own driver's pay for a month, as the company shows it (HR > Earnings >
# Show Pay to Drivers), with the statement data for earlier months.
module Api
  module V1
    module DriverApp
      class EarningsController < BaseController
        before_action :require_membership!

        # GET /driver/earnings?month=2026-11
        def show
          out = ::DriverApp::Earnings.call(member: current_membership, month: params[:month])
          render_data out, DriverEarningBlueprint
        rescue ::DriverApp::Earnings::Hidden
          render_error(:forbidden, "Your company does not show pay in the app", code: "earnings_hidden")
        end
      end
    end
  end
end
