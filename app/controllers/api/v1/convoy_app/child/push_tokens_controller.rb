# The child phone's push token (goes with the child session; a parent's Sign Out removes it).
module Api
  module V1
    module ConvoyApp
      module Child
        class PushTokensController < BaseController
          # PUT /app/child/push_token { push_token, platform? } → 204
          def update
            current_child_session.register_push!(params[:push_token], platform: params[:platform])
            head :no_content
          end

          # DELETE /app/child/push_token → 204
          def destroy
            current_child_session.update!(push_token: nil)
            head :no_content
          end
        end
      end
    end
  end
end
