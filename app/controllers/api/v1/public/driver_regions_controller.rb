# Regions for the Driver app's Select Your Region screen (public: it runs before log-in). Open regions can be picked; the
# others show "Coming soon". A saved region that was closed later falls back to the first open one on the phone.
#   GET /api/v1/driver/regions → { data: [{ code, name, open, phone_prefix }] }
module Api
  module V1
    module Public
      class DriverRegionsController < ApplicationController
        include ErrorHandling

        def index
          rows = Country.ordered.map { it.slice(:code, :name, :open, :phone_prefix).symbolize_keys }
          return unless stale?(etag: rows, public: true)

          expires_in 30.seconds, public: true
          render json: { data: rows }
        end
      end
    end
  end
end
