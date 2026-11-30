# Child Home (WIP D3a): the next leg, Coming up, After school, help line, unread count.
module Api
  module V1
    module ConvoyApp
      module Child
        class HomeController < BaseController
          # GET /app/child/home → { child, unread, leg, coming_up, after_school, help }
          def show
            render json: { data: ::ConvoyApp::Child::Home.call(session: current_child_session) }
          end
        end
      end
    end
  end
end
