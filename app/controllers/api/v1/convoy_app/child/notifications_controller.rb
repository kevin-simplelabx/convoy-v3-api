# The child's bell (WIP D3a): the last 7 days, and Mark all read when the list opens.
module Api
  module V1
    module ConvoyApp
      module Child
        class NotificationsController < BaseController
          # GET /app/child/notifications → { data: [notification], meta: { unread, empty_text, kept_text } }
          def index
            render json: service.call
          end

          # POST /app/child/notifications/read_all → { updated, unread: 0 }
          def read_all
            render json: { data: { updated: service.read_all, unread: 0 } }
          end

          private

          def service = ::ConvoyApp::Child::Notifications.new(session: current_child_session)
        end
      end
    end
  end
end
