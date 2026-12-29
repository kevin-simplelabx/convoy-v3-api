# Convoy Driver app › What Changed › Got It (V9-D1). The changes themselves are on the runs (GET /driver/runs, /driver/runs/:id).
module Api
  module V1
    module DriverApp
      class RouteChangesController < BaseController
        before_action :require_membership!

        # POST /driver/route_changes/:id/seen { trip_id (the run id), seen_at } → { id, seen_at }; again = the first time stays.
        def seen
          render json: { data: ::DriverApp::SeeRouteChange.call(member: current_membership, id: params[:id], trip_id: params[:trip_id], seen_at: params[:seen_at]) }
        end
      end
    end
  end
end
