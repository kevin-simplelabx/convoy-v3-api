# Watch Live (WIP D3b): the child's morning bus on the map, from 10 minutes before it reaches the child's stop.
module Api
  module V1
    module ConvoyApp
      module Child
        class LiveController < BaseController
          # GET /app/child/live → { state, label, title, text, occurrence_id, eta, stop, look_for, position, path }
          def show
            render json: { data: ::ConvoyApp::Child::Live.call(session: current_child_session) }
          end
        end
      end
    end
  end
end
