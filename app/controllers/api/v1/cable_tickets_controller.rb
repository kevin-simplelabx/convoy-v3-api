# Convoy OS WebSocket: a one-time ticket linked to this sign-in's Bearer token, to open /cable (websocket.md § Convoy OS).
# Signing out (or being suspended / removed) closes the socket.
module Api
  module V1
    class CableTicketsController < BaseController
      skip_after_action :verify_authorized

      # POST /cable_ticket → { ticket, expires_in, url }
      def create
        render json: { data: { ticket: CableTicket.issue!(current_jwt), expires_in: CableTicket::TTL.to_i, url: "/cable" } }, status: :created
      end
    end
  end
end
