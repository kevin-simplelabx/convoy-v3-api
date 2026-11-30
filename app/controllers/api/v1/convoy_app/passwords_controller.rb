# Convoy App passwords. Forgot Password (signed out): personal email → code → New Password → Save and Log In (this phone
# signed in, every other phone signed out). Account Details › Log-in card: Set (needs a personal email) or Change (needs
# the current password; other phones signed out).
module Api
  module V1
    module ConvoyApp
      class PasswordsController < BaseController
        skip_before_action :authenticate_app!, only: %i[code verify reset]
        skip_before_action :require_profile!, only: %i[code verify reset]

        # POST /app/password/code { email } → { kind, value, display, expires_in } (422 no_account | work_email)
        def code
          render json: { data: ::ConvoyApp::Passwords.send_code(email: params.require(:email), ip: request.remote_ip) }
        end

        # POST /app/password/verify { email, code } → { reset_token, expires_in }
        def verify
          render json: { data: ::ConvoyApp::Passwords.verify(email: params.require(:email), code: params.require(:code)) }
        end

        # POST /app/password/reset { reset_token, password, password_confirmation, device_id, device_name, platform } → the session
        def reset
          token, @current_app_jwt = ::ConvoyApp::Passwords.reset(token: params.require(:reset_token), password: params[:password],
                                                                password_confirmation: params[:password_confirmation], device:)
          render_session(token:)
        end

        # PUT /app/password { password, password_confirmation, current_password (Change) } → { password_set, signed_out }
        def update
          render json: { data: ::ConvoyApp::Passwords.update(jwt: current_app_jwt, password: params[:password],
                                                              password_confirmation: params[:password_confirmation],
                                                              current_password: params[:current_password]) }
        end
      end
    end
  end
end
