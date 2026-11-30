# Convoy App › Home › Request Access card (an account made on the Work tab with no shuttle linked): Send Request passes the
# ask on (to the transport companies with a client on the domain, else to Convoy as a lead; the answer is the same).
module Api
  module V1
    module ConvoyApp
      class AccessRequestsController < BaseController
        # POST /app/access_requests { company_name, message } → 201 { access_requested_at, company_name, email }
        def create
          request = ::ConvoyApp::RequestAccess.call(account: current_account, company_name: params[:company_name], message: params[:message])
          render json: { data: { access_requested_at: request.created_at, company_name: request.company_name, email: request.email } }, status: :created
        end
      end
    end
  end
end
