# Map lookups for the screens, so the OneMap token stays on the server: a postal code and a place search.
module Api
  module V1
    class GeoController < BaseController
      # GET /geo/postal/:code — { data: { lat, lng, address } }; 404 not_found when OneMap does not know the code; 503
      # geo_unavailable when OneMap cannot be reached (nothing is kept then, ask again later).
      def postal
        authorize :geo, :postal?
        point = Geo::OneMap.lookup(params[:code]) or return render_error(:not_found, "Postal code not found", code: "not_found")
        render json: { data: point }
      end

      # GET /geo/search?q= — { data: [{ lat, lng, address }], meta: { source: "onemap" | "photon" } }; 422 under 2 characters.
      def search
        authorize :geo, :search?
        found = Geo::Search.call(text: params[:q])
        render json: { data: found[:places], meta: { source: found[:source] } }
      end
    end
  end
end
