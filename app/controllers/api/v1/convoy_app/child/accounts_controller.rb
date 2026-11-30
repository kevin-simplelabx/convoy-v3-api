# Child Account (WIP D3a): Your Family, who signed the child in, the two notification switches, quiet time.
module Api
  module V1
    module ConvoyApp
      module Child
        class AccountsController < BaseController
          # GET /app/child/account → { child, family, signed_in, notifications, quiet_time }
          def show
            render json: { data: service.show }
          end

          # PATCH /app/child/account { notify_near?, notify_changes? } → the account as above; 422 when not true / false
          def update
            render json: { data: service.update(params.permit(:notify_near, :notify_changes)) }
          end

          private

          def service = ::ConvoyApp::Child::Account.new(session: current_child_session)
        end
      end
    end
  end
end
