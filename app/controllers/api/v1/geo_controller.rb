# Map lookups for the screens, so the OneMap token stays on the server: a postal code, a place search and the place at a position.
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

      # GET /geo/search?q=&limit= — { data: [{ lat, lng, address, name, postal }], meta: { source: "onemap" | "photon" } }; `limit`
      # 1–10 (default 5); 422 under 2 characters.
      def search
        authorize :geo, :search?
        found = Geo::Search.call(text: params[:q], limit: params[:limit] || 5)
        render json: { data: found[:places], meta: { source: found[:source] } }
      end

      # GET /geo/reverse?lat=&lng= — the place at a map position (a dragged pin): { data: { lat, lng, address, name, postal } | null,
      # meta: { source } }; data is null when there is no building within 40 m.
      def reverse
        authorize :geo, :reverse?
        found = Geo::Reverse.call(lat: params[:lat], lng: params[:lng])
        render json: { data: found[:place], meta: { source: found[:source] } }
      end
    end
  end
end
