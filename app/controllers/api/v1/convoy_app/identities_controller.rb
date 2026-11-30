# Convoy App › Account › Mobile and Emails: every verified mobile and email (personal or work; any of them signs in),
# what each is used for, and adding one with a code (Add Work Email, Add / Change Mobile, Add / Change Personal Email,
# Verify Again of a work email). A verified work email also answers which organisations found it (`invitations`).
# Change Mobile / Change Personal Email start with "Confirm it is you" (confirm → confirm_token); the first personal email
# also sets the password.
module Api
  module V1
    module ConvoyApp
      class IdentitiesController < BaseController
        skip_before_action :require_profile!

        # GET /app/identities
        def index = render_identities

        # POST /app/identities/code { kind (mobile|email), value, tag (personal|work), replace (Change), confirm_token (Change),
        #   password + password_confirmation (first personal email) } → { kind, value, display, tag, replace, expires_in }
        def code
          render json: { data: ::ConvoyApp::Identities::SendCode.call(account: current_account, ip: request.remote_ip, **input) }
        end

        # POST /app/identities/verify { the same as code, code } → { identity, outcome, told, identities, invitations, account }
        #   invitations: links (Organisations shape) this work email found and the person has not answered; [] = nothing linked yet
        #   told: the old mobile / email told of a Change ("We told …, in case it was not you"), else null
        def verify
          result = ::ConvoyApp::Identities::Verify.call(account: current_account, code: params.require(:code), **input)
          current_account.reload # the list changed under this same object
          render json: { data: { outcome: result[:outcome], told: result[:told], identity: identity_json(result[:identity]),
                                    identities: identities_json, invitations: invitations_for(result[:identity]),
                                    login: current_account.login_info } }
        end

        # POST /app/identities/confirm/code { identity_id } → { sent_to { kind, display }, expires_in } (code to that contact)
        def confirm_code
          render json: { data: ::ConvoyApp::Identities::Confirm.send_code(account: current_account, identity: confirm_identity,
                                                                           ip: request.remote_ip) }
        end

        # POST /app/identities/confirm { identity_id, challenge + signature (Face ID) | password | code } → { confirm_token, expires_in }
        def confirm
          render json: { data: ::ConvoyApp::Identities::Confirm.call(jwt: current_app_jwt, identity: confirm_identity, password: params[:password],
                                                                      code: params[:code], challenge: params[:challenge],
                                                                      signature: params[:signature]) }
        end

        # DELETE /app/identities/:id
        def destroy
          ::ConvoyApp::Identities::Remove.call(identity: current_account.identities.find(params[:id]))
          current_account.reload # Remove loaded the list on this same object before the delete
          render_identities
        end

        private

        def input
          { kind: params[:kind], value: params[:value], tag: params[:tag], replace: params[:replace], confirm_token: params[:confirm_token],
            password: params[:password], password_confirmation: params[:password_confirmation] }
        end

        def confirm_identity = current_account.identities.find(params.require(:identity_id))

        def render_identities = render(json: { data: identities_json })

        def uses = @uses ||= ::ConvoyApp::Identities::Uses.call(account: current_account)

        def invitations_for(identity)
          return [] unless identity.email? && identity.work?

          ::ConvoyApp::OrganisationLinks.call(account: current_account).select { it[:status] == "invited" && it[:matched_email] == identity.value }
        end

        def identities_json = current_account.identities.map { identity_json(it) }

        def identity_json(identity) = AppIdentityBlueprint.render_as_hash(identity, uses: uses[identity.id] || [])
      end
    end
  end
end
