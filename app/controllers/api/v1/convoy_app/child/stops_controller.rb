# Child My Stops (WIP D3a): the home stop and the school bus bay.
module Api
  module V1
    module ConvoyApp
      module Child
        class StopsController < BaseController
          # GET /app/child/stops → { stops: [home, school], footer }
          def index
            render json: { data: ::ConvoyApp::Child::Stops.call(session: current_child_session) }
          end
        end
      end
    end
  end
end
