# Ask My Parent (WIP D3b): in the morning, the child asks not to take today's afternoon bus; the parents get an alert.
module Api
  module V1
    module ConvoyApp
      module Child
        class SkipRequestsController < BaseController
          # POST /app/child/skip_request { reason: family | activity | unwell | other } → 201 the After school card's ask
          # 422 closed | not_required | already_asked
          def create
            render json: { data: ::ConvoyApp::Child::AskParent.call(session: current_child_session, reason: params.require(:reason)) }, status: :created
          end
        end
      end
    end
  end
end
