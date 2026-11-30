# Convoy App › Create Account, steps 1–2: a mobile or a personal email (not on an account yet), then its code makes the
# account and signs this phone in. Step 3 (Your Name) is PATCH /app/profile; step 4 (Secure Your Account) is Mobile and
# Emails (the other contact; the first personal email also sets the password) and PUT /app/password.
module Api
  module V1
    module ConvoyApp
      class SignupsController < BaseController
        skip_before_action :authenticate_app!
        skip_before_action :require_profile!

        # POST /app/signup/code { mobile } or { email } → { kind, value, display, expires_in } (422 account_exists)
        def code
          render json: { data: ::ConvoyApp::SignUp.send_code(mobile: params[:mobile], email: params[:email], ip: request.remote_ip) }
        end

        # POST /app/signup { mobile | email, code, device_id, device_name, platform } → the session (profile_complete false)
        def create
          token, @current_app_jwt = ::ConvoyApp::SignUp.create(mobile: params[:mobile], email: params[:email], code: params.require(:code),
                                                               device:)
          render_session(token:)
        end
      end
    end
  end
end
