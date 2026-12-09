# Convoy App › Shuttles list (V3 H1): Your Shuttles, Find a Route, regions, My Usual Shuttle and the employer switch.
module Api
  module V1
    module ConvoyApp
      class ShuttlesController < ShuttleBaseController
        # GET /app/shuttles?employer_id=&region_id=&lat=&lng=&q=&site= → { employers, employer, region, home_region, away, travel,
        #   location, usual, mine, sites, q, site, found, groups, routes } (see .api-documents/convoy-app/shuttles.md § 2)
        #   employers = [] when the person has no live staff link (the app shows "Shuttles Come From Your Employer").
        def index
          render json: { data: ::ConvoyApp::Shuttles::RouteList.call(account: current_account, **params.permit(:employer_id, :region_id, :lat, :lng, :q, :site).to_h.symbolize_keys) }
        end
      end
    end
  end
end
