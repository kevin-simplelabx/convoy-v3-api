# Biometric log-in on this phone (Fingerprint, Face ID, Face Unlock): turn on with the phone's public key, turn off.
# Turning on more than 10 minutes after a code / password sign-in (from Settings) needs "Confirm it's you" (an SMS code).
module Api
  module V1
    module DriverApp
      class BiometricController < BaseController
        # POST /driver/biometric/code → { phone_display, expires_in } (SMS code to the account's mobile)
        def code
          render json: { data: ::DriverApp::Biometric.send_code(jwt: current_driver_jwt, ip: request.remote_ip) }
        end

        # PUT /driver/biometric { public_key, code } → { biometric: true, enabled_at }
        def update
          phone = ::DriverApp::Biometric.turn_on(jwt: current_driver_jwt, public_key: params.require(:public_key), code: params[:code])
          render json: { data: { biometric: true, enabled_at: phone.biometric_enabled_at } }
        end

        # DELETE /driver/biometric
        def destroy
          ::DriverApp::Biometric.turn_off(jwt: current_driver_jwt)
          head :no_content
        end
      end
    end
  end
end
