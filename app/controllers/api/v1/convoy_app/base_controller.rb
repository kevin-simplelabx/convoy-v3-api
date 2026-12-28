# Base for the Convoy App API (/api/v1/app, Bearer token of scope app_account). Convoy OS, Client Portal and Driver app
# tokens are refused here, and an app token is refused by them. The account is platform-wide; work on a company's data
# runs inside that company (tenant) for each link. Changes are audited as the account. Everything a person reaches is their
# own (account, Family, links), so access is by scoping, not Pundit. Until Create Your Account is done (name and terms)
# only the session, profile, identities and device calls work. Times in texts follow the account's Time Format.
module Api
  module V1
    module ConvoyApp
      class BaseController < ApplicationController
        include ErrorHandling

        before_action :authenticate_app!
        before_action :require_profile!
        around_action :as_account

        private

        def authenticate_app!
          raise ErrorHandling::Unauthenticated unless current_app_jwt
        end

        def current_app_jwt
          return @current_app_jwt if defined?(@current_app_jwt)

          @current_app_jwt = ::ConvoyApp::FindToken.call(token: request.authorization.to_s[/\ABearer\s+(\S+)\z/i, 1])
        end

        def current_account = current_app_jwt&.app_account

        def require_profile!
          return if current_account.profile_complete?

          render_error(:forbidden, "Create your account first", code: "profile_required")
        end

        def as_account(&)
          Audited.audit_class.as_user(current_account) { Current.set(time_format: current_account&.time_format, &) }
        end

        def render_data(object, blueprint, status: :ok, **options)
          render json: { data: blueprint.render_as_hash(object, **options) }, status:
        end

        # The phone a log-in comes from (device_id, device_name, platform).
        def device = ::ConvoyApp.device!(params)

        # A log-in answer: the session with its token, or the new-phone step ({ next: "new_device", ... }).
        def render_admitted(result)
          return render(json: { data: result[:new_device] }) if result[:new_device]

          token, @current_app_jwt = result[:signed_in]
          render_session(token:, work_link: result[:work_link])
        end

        # The session: { token, token_type, expires_at } after a log-in, the account with this_phone, and splash_audiences (V5-G1).
        # work_link: only when the Work tab has just created the account (ConvoyApp::WorkLogIn#work_link).
        def render_session(token: nil, work_link: nil)
          jwt = current_app_jwt
          render json: {
            data: {
              **(token ? { token:, token_type: "Bearer", expires_at: jwt.exp.iso8601 } : {}),
              account: AppAccountBlueprint.render_as_hash(jwt.app_account.decorate, jwt:),
              splash_audiences: ::ConvoyApp::SplashAudiences.call(account: jwt.app_account),
              **(work_link ? { work_link: } : {})
            }
          }
        end
      end
    end
  end
end
