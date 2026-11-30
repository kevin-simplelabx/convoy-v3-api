# Forgot Password (from Log in, signed out): email → 6-digit code by email → new password (every phone logged out).
# Change Password (Account Security, signed in): current + new password (other phones logged out).
module Api
  module V1
    module DriverApp
      class PasswordsController < BaseController
        skip_before_action :authenticate_driver!, only: %i[code verify reset]

        # POST /driver/password/code { email } → { email, expires_in } (same answer for an unknown email)
        def code
          render json: { data: ::DriverApp::Passwords.send_code(email: params.require(:email), ip: request.remote_ip) }
        end

        # POST /driver/password/verify { email, code } → { reset_token, expires_in }
        def verify
          render json: { data: ::DriverApp::Passwords.verify(email: params.require(:email), code: params.require(:code)) }
        end

        # POST /driver/password/reset { reset_token, password, password_confirmation } → { email }
        def reset
          account = ::DriverApp::Passwords.reset(token: params.require(:reset_token), password: params[:password],
                                                 password_confirmation: params[:password_confirmation])
          render json: { data: { email: account.email } }
        end

        # PATCH /driver/password { current_password, password, password_confirmation } → { signed_out }
        def update
          signed_out = ::DriverApp::Passwords.change(jwt: current_driver_jwt, current_password: params[:current_password],
                                                     password: params[:password], password_confirmation: params[:password_confirmation])
          render json: { data: { signed_out: } }
        end
      end
    end
  end
end
