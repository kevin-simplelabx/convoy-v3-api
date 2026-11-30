# Convoy Driver app sign-in. Region first; mobile number (with "+" and the dial code) → one-time code (SMS; always
# 123456 for now) → token; the first correct code creates the account. Email and password also sign in once the driver
# has set them. On a phone the account has not used before, an account with a verified email gets an email code too
# (new_device). Biometric log-in signs a challenge with the phone's key. Every sign-in sends the phone (device_id,
# device_name, platform) and the region (country). Several phones may be signed in (Logged-in Devices). The session lists
# the driver's companies; one is picked (PATCH) to work in.
module Api
  module V1
    module DriverApp
      class SessionsController < BaseController
        skip_before_action :authenticate_driver!, only: %i[code create email new_device new_device_code challenge biometric]

        # POST /driver/session/code { phone, country } → { phone, phone_display, new_account, expires_in }
        def code
          render json: { data: ::DriverApp::SendCode.call(phone: params.require(:phone), country: params.require(:country), ip: request.remote_ip) }
        end

        # POST /driver/session { phone, code, country, device_id, device_name, platform } → the session, or the new-device step
        def create
          render_admitted ::DriverApp::SignIn.call(phone: params.require(:phone), code: params.require(:code), device:, ip: request.remote_ip)
        end

        # POST /driver/session/email { email, password, country, device_id, device_name, platform }
        def email
          account = DriverAccount.find_by(email: DriverAccount.normalize_value_for(:email, params.require(:email)))
          unless account&.password_set? && account.valid_password?(params.require(:password))
            return render_error(:unauthorized, "Email or password is incorrect")
          end

          render_admitted ::DriverApp::Admit.call(account:, method: :password, device:, ip: request.remote_ip)
        end

        # POST /driver/session/new_device { pending_token, code } → the session (Extra Verification)
        def new_device
          token, @current_driver_jwt = ::DriverApp::NewDevice.finish(token: params.require(:pending_token), code: params.require(:code))
          render_session(token:)
        end

        # POST /driver/session/new_device/code { pending_token } → a new email code
        def new_device_code
          render json: { data: ::DriverApp::NewDevice.resend(token: params.require(:pending_token), ip: request.remote_ip) }
        end

        # POST /driver/session/challenge { device_id } → { challenge, expires_in }
        def challenge
          render json: { data: ::DriverApp::Biometric.challenge(device_id: params.require(:device_id)) }
        end

        # POST /driver/session/biometric { device_id, challenge, signature, country, device_name, platform } → the session
        def biometric
          token, @current_driver_jwt = ::DriverApp::Biometric.sign_in(device:, challenge: params.require(:challenge),
                                                                     signature: params.require(:signature))
          render_session(token:)
        end

        def show = render_session

        # PATCH /driver/session { membership } — Switch Company: the key of an active membership ("driver-4").
        def update
          member = current_account.membership(params.require(:membership))
          raise ActiveRecord::RecordNotFound unless member

          ::DriverApp::PickMembership.call(jwt: current_driver_jwt, member:)
          render_session
        end

        # DELETE /driver/session — Log Out (this phone; its biometric log-in stays on).
        def destroy
          ::DriverApp::SignOut.call(jwt: current_driver_jwt)
          head :no_content
        end

        private

        def device = ::DriverApp.device!(params)

        def render_admitted(result)
          return render(json: { data: result[:new_device] }) if result[:new_device]

          token, @current_driver_jwt = result[:signed_in]
          render_session(token:)
        end

        def render_session(token: nil)
          jwt = current_driver_jwt
          memberships = jwt.driver_account.memberships
          render json: {
            data: {
              **(token ? { token:, token_type: "Bearer", expires_at: jwt.exp.iso8601 } : {}),
              account: DriverAccountBlueprint.render_as_hash(jwt.driver_account.decorate),
              this_phone: { biometric: jwt.driver_phone&.biometric? || false, sign_in_method: jwt.sign_in_method },
              **(jwt.deletion_cancelled ? { notice: { kind: "deletion_cancelled", message: "Deletion cancelled" } } : {}),
              shift: ::DriverApp::Shift.state(jwt.driver_account),
              memberships: DriverMembershipBlueprint.render_as_hash(memberships),
              current: memberships.find { |m| DriverMembership.key(m) == jwt.membership_key }&.then { DriverMembershipBlueprint.render_as_hash(it) }
            }
          }
        end
      end
    end
  end
end
