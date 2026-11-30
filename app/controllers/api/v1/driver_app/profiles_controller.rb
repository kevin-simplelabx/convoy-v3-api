# Convoy Driver app › Account: the portable profile (Personal Details, Complete My Profile, Driving Credentials list,
# Career Metrics) and the email and password used to sign in without a code.
module Api
  module V1
    module DriverApp
      class ProfilesController < BaseController
        # GET /driver/profile
        def show = render_profile

        # PATCH /driver/profile { profile: { name, date_of_birth, nationality, residential_status, id_number, address,
        #                                     postal_code, photo (file), remove_photo } }
        def update
          ::DriverApp::SaveProfile.call(account: current_account, params: params.expect(profile: [ *DriverAccount::PROFILE_FIELDS, :photo, :remove_photo ]))
          render_profile
        end

        # PATCH /driver/profile/email { email, password, password_confirmation, current_password } → the profile; a new
        # email gets a code (email_code { expires_in }) to verify it with POST /driver/profile/email/verify.
        def email
          code = ::DriverApp::SetEmail.call(jwt: current_driver_jwt, ip: request.remote_ip,
                                            **params.permit(:email, :password, :password_confirmation, :current_password).to_h.symbolize_keys)
          render_profile(email_code: code && { expires_in: DriverCode::TTL.to_i, **::DriverApp.dev_code(code) })
        end

        # POST /driver/profile/email/code → { email_masked, expires_in } (a new code to the unverified email)
        def email_code
          code = ::DriverApp::SetEmail.send_code(current_account, ip: request.remote_ip)
          render json: { data: { email_masked: current_account.email_masked, expires_in: DriverCode::TTL.to_i, **::DriverApp.dev_code(code) } }
        end

        # POST /driver/profile/email/verify { code } → the profile (email_verified: true)
        def email_verify
          ::DriverApp::SetEmail.verify(current_account, code: params.require(:code))
          render_profile
        end

        private

        def render_profile(email_code: nil)
          account = current_account.reload
          metrics = ::DriverApp::Metrics.summary(members: account.memberships.reject(&:pending?), current_key: current_driver_jwt.membership_key)
          data = DriverAccountBlueprint.render_as_hash(account.decorate, view: :profile).merge(metrics:)
          render json: { data: email_code ? data.merge(email_code:) : data }
        end
      end
    end
  end
end
