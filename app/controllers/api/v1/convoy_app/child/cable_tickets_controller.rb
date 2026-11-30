# Child mode WebSocket: a one-time ticket to open /cable (then subscribe { channel: "ChildChannel" }).
module Api
  module V1
    module ConvoyApp
      module Child
        class CableTicketsController < BaseController
          # POST /app/child/cable_ticket → { ticket, expires_in, url }
          def create
            render json: { data: { ticket: CableTicket.issue!(current_child_session), expires_in: CableTicket::TTL.to_i, url: "/cable" } }, status: :created
          end
        end
      end
    end
  end
end
