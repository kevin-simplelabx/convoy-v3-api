# Road time and road line for the trip form (V8-C3), from the server so the line and the time always agree.
module Api
  module V1
    class RoadsController < BaseController
      # POST /roads/estimate { points: [{ lat, lng } | null], depart_at } — see Roads::Estimate for the answer.
      def estimate
        authorize :road, :estimate?
        render json: { data: Roads::Estimate.call(points: points, depart_at: params[:depart_at]) }
      end

      private

      # Rails drops a null from a JSON array before the controller sees it, which would shift every index after a stop
      # without a pin, so the points are read from the raw body.
      def points
        body = request.media_type == "application/json" ? JSON.parse(request.raw_post.presence || "{}") : nil
        body.is_a?(Hash) ? body["points"] : params[:points].presence
      rescue JSON::ParserError
        raise ApplicationService::Error.new("The body is not valid JSON", code: "invalid", field: "points")
      end
    end
  end
end
