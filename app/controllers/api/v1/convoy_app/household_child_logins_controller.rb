# Convoy App › Household › child › Child Login (parent side). Only an adult with rights on the child (Mother / Father, the
# Family Admin, or that child's guardian) may make codes or sign the child out; others read the state (403 not_allowed).
module Api
  module V1
    module ConvoyApp
      class HouseholdChildLoginsController < HouseholdBaseController
        before_action :load_child
        before_action :require_rights!, except: :show

        # GET /app/household/dependants/:dependant_id/child_login
        #   → { dependant_id, first_name, state: off | waiting | signed_in, can_manage,
        #       session: { device, platform, since, signed_in_by: { member_id, name }, last_used_at } | null }
        def show
          session = ChildSession.find_by(dependant_id: @child.id)
          render json: {
            data: {
              dependant_id: @child.id, first_name: @child.first_name, state: ::ConvoyApp::ChildLogin.states([ @child.id ])[@child.id][:state],
              can_manage: ::ConvoyApp::ChildLogin.rights?(current_member, @child),
              session: session && { device: ::ConvoyApp::ChildLogin.device_label(session), platform: session.platform, since: session.created_at.iso8601,
                                    signed_in_by: { member_id: session.signed_in_by_id, name: session.signed_in_by_name },
                                    last_used_at: session.last_used_at&.iso8601 }
            }
          }
        end

        # POST /app/household/dependants/:dependant_id/child_login/code → 201 { qr, expires_at, expires_in }
        def code
          render json: { data: ::ConvoyApp::ChildLogin::IssueCode.call(member: current_member, dependant: @child) }, status: :created
        end

        # DELETE /app/household/dependants/:dependant_id/child_login/code (Cancel)
        def cancel_code
          ::ConvoyApp::ChildLogin::CancelCode.call(dependant: @child)
          head :no_content
        end

        # DELETE /app/household/dependants/:dependant_id/child_login (Sign Out)
        def destroy
          ::ConvoyApp::ChildLogin::SignOut.call(dependant: @child)
          head :no_content
        end

        private

        def load_child
          @child = household.dependants.find { it.id == params[:dependant_id].to_i } or raise ActiveRecord::RecordNotFound
        end

        def require_rights!
          return if ::ConvoyApp::ChildLogin.rights?(current_member, @child)

          render_error(:forbidden, "Only #{@child.first_name}'s parents or guardians can do this", code: "not_allowed")
        end
      end
    end
  end
end
