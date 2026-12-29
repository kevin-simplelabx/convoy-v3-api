# Route changes of trips and School Bus routes (V9-R3): when the driver and the riders / parents are told.
module Api
  module V1
    class RouteChangesController < BaseController
      # GET /route_changes/:id — the Route Changes dialog: what changes, and each driver's first run with it (Seen / Told / Not Seen).
      def show
        render_dialog authorize(policy_scope(RouteChange).find(params[:id]))
      end

      # POST /route_changes/:id/told { trip_id (trips[].trip_id; left out = all not seen) } — Mark as Told; who and when are kept.
      def told
        change = authorize policy_scope(RouteChange).find(params[:id])
        render_dialog RouteChanges::MarkTold.call(change, user: current_user, trip_id: params[:trip_id])
      end

      # PATCH /route_changes/:id/tell { tell: { driver_mode: now | at, driver_at, others_mode: now | at | none, others_at } } — Tell Now,
      # Change Time. Only the side that still waits (422 not_waiting).
      def tell
        change = authorize policy_scope(RouteChange).find(params[:id])
        render_data RouteChanges::ChangeTell.call(change, params.require(:tell).permit(TripPolicy::TELL)), RouteChangeBlueprint
      end

      private

      def render_dialog(change) = render json: { data: RouteChanges::Dialog.new(change).call(user_can: policy(change).told?) }
    end
  end
end
