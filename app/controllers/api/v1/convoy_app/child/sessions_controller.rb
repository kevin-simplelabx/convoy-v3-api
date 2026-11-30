# Child Sign-In (the child's phone scans the parent's Child Login QR) and the child mode session. There is no sign-out for
# the child: an adult signs them out from Household (DELETE /app/household/dependants/:id/child_login).
module Api
  module V1
    module ConvoyApp
      module Child
        class SessionsController < BaseController
          skip_before_action :authenticate_child!, only: :create

          # POST /app/child/session { code, device_id, device_name, platform }
          #   → 201 { token, token_type, pass_key: { id, secret, period, format, server_time }, child, signed_in_by, since, device, server_time }
          #   422 code_not_recognised | code_expired | code_used | try_again
          def create
            token, session = ::ConvoyApp::ChildLogin::SignIn.call(code: params.require(:code), device: ::ConvoyApp.device!(params))
            render_child_session(session, token:, status: :created)
          end

          # GET /app/child/session → the session as above, without token / pass_key
          def show
            render_child_session(current_child_session)
          end

          # GET /app/child/pass_key → { id, secret, period, format } (when the phone lost its copy)
          def pass_key
            render json: { data: ::ConvoyApp::ChildLogin::Pass.key(current_child_session) }
          end
        end
      end
    end
  end
end
