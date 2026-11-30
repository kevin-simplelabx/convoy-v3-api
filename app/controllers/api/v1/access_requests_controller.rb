# Convoy App Request Access asks routed to this transport company (a client of ours has the person's work email domain on
# Staff Access, not declined): who asked, from which work email, the company they typed and their message. Read only; no
# HTML screen yet (the prototype keeps them for a later Convoy OS screen). Convoy Admin: view only, inside the company.
module Api
  module V1
    class AccessRequestsController < BaseController
      # GET /access_requests?client_id= → newest first, paged
      def index
        authorize AccessRequest
        scope = AccessRequest.where(company_id: current_company.id).includes(:client).order(created_at: :desc, id: :desc)
        scope = scope.where(client_id: params[:client_id]) if params[:client_id].present?
        render_page scope, AccessRequestBlueprint
      end
    end
  end
end
