# Convoy App Log In (tabs Mobile | Email | Work) and the session. Log In never creates an account, except the Work tab
# (Create Account: SignupsController). Mobile: code (always 123456 for now); Email: personal email + password; Work: a code
# to the work email each time. On a phone the account has not used before, a second code goes to its other personal
# contact (new_device). Face ID signs a challenge with the phone's key. Every log-in sends the phone (device_id,
# device_name, platform). Several phones may be signed in at once.
module Api
  module V1
    module ConvoyApp
      class SessionsController < BaseController
        skip_before_action :authenticate_app!, except: %i[show destroy]
        skip_before_action :require_profile!

        # POST /app/session/code { mobile } → { kind, value, display, expires_in } (no_account before any code)
        def code
          render json: { data: ::ConvoyApp::SendCode.call(mobile: params.require(:mobile), ip: request.remote_ip) }
        end

        # POST /app/session { mobile, code, device_id, device_name, platform } → the session, or the new-phone step
        def create
          render_admitted ::ConvoyApp::SignIn.call(mobile: params.require(:mobile), code: params.require(:code), device:, ip: request.remote_ip)
        end

        # POST /app/session/email { email, password, device_id, device_name, platform }
        #   → the session or the new-phone step; 422 no_account | work_email | no_password | wrong_password
        def email
          render_admitted ::ConvoyApp::EmailLogIn.call(email: params.require(:email), password: params.require(:password), device:,
                                                       ip: request.remote_ip)
        end

        # POST /app/session/work/code { email } → { kind, value, display, expires_in } (422 personal_email)
        def work_code
          render json: { data: ::ConvoyApp::WorkLogIn.send_code(email: params.require(:email), ip: request.remote_ip) }
        end

        # POST /app/session/work { email, code, device_id, device_name, platform } → the session (a new account when no one
        #   has the work email: profile_complete false), or the new-phone step
        def work
          render_admitted ::ConvoyApp::WorkLogIn.sign_in(email: params.require(:email), code: params.require(:code), device:,
                                                         ip: request.remote_ip)
        end

        # POST /app/session/new_device { pending_token, code } → the session
        def new_device
          token, @current_app_jwt = ::ConvoyApp::NewDevice.finish(token: params.require(:pending_token), code: params.require(:code))
          render_session(token:)
        end

        # POST /app/session/new_device/code { pending_token } → a new second code
        def new_device_code
          render json: { data: ::ConvoyApp::NewDevice.resend(token: params.require(:pending_token), ip: request.remote_ip) }
        end

        # POST /app/session/challenge { device_id } → { challenge, expires_in } (Face ID log-in, and Confirm it is you)
        def challenge
          render json: { data: ::ConvoyApp::Biometric.challenge(device_id: params.require(:device_id)) }
        end

        # POST /app/session/biometric { device_id, challenge, signature, device_name, platform } → the session
        def biometric
          token, @current_app_jwt = ::ConvoyApp::Biometric.sign_in(device:, challenge: params.require(:challenge),
                                                                  signature: params.require(:signature))
          render_session(token:)
        end

        # GET /app/session
        def show = render_session

        # DELETE /app/session — Sign Out (this phone; its push token goes too, its Face ID stays on).
        def destroy
          current_app_jwt.destroy!
          head :no_content
        end
      end
    end
  end
end
