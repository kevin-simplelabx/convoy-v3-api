# Account Details › Log-in card › Log In With Face ID (this phone): turn on with the phone's public key, turn off. Turning
# on more than 10 minutes after a code or password log-in needs the password or a "Confirm it is you" code (R6).
module Api
  module V1
    module ConvoyApp
      class BiometricController < BaseController
        # POST /app/biometric/code → { sent_to { kind, display }, expires_in }
        def code
          render json: { data: ::ConvoyApp::Biometric.send_code(jwt: current_app_jwt, ip: request.remote_ip) }
        end

        # PUT /app/biometric { public_key, password | code } → { biometric: true, enabled_at }
        def update
          phone = ::ConvoyApp::Biometric.turn_on(jwt: current_app_jwt, public_key: params.require(:public_key), password: params[:password],
                                                 code: params[:code])
          render json: { data: { biometric: true, enabled_at: phone.biometric_enabled_at } }
        end

        # DELETE /app/biometric
        def destroy
          ::ConvoyApp::Biometric.turn_off(jwt: current_app_jwt)
          head :no_content
        end
      end
    end
  end
end
