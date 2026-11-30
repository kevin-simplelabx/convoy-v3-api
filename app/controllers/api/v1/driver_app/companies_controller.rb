# Convoy Driver app › Account › Transport Company and invitations: the companies a driver works for (active), is invited
# by (pending) or has left (past, Employment History), and the driver's answers. A company is named by membership key.
module Api
  module V1
    module DriverApp
      class CompaniesController < BaseController
        # GET /driver/companies
        def index
          members = current_account.memberships
          render_data members, DriverMembershipBlueprint, metrics: ::DriverApp::Metrics.call(members: members.reject(&:pending?))
        end

        # GET /driver/companies/:key → the company's profile and the driver's metrics with it. Also for a request the
        # driver declined or that expired (View Company Profile on a bell line).
        def show
          member = request_record(params[:key]) or raise ActiveRecord::RecordNotFound
          render json: { data: DriverCompanyProfileBlueprint.render_as_hash(::DriverApp::CompanyProfile.call(account: current_account, member:)) }
        end

        # POST /driver/companies/:key/accept | decline | disconnect
        def accept = respond_with_action(:accept)
        def decline = respond_with_action(:decline)
        def disconnect = respond_with_action(:disconnect)

        private

        # The driver's record with this key in any status but deleted (memberships leaves out declined ones).
        def request_record(key)
          type, id = key.to_s.match(/\A(driver|operator_driver)-(\d+)\z/)&.captures
          return unless type

          ActsAsTenant.without_tenant do
            DriverMembership::CLASSES.fetch(type).constantize.kept.includes(:company).find_by(id:, driver_account_id: current_account.id)
          end
        end

        def respond_with_action(action)
          member = current_account.membership(params[:key])
          raise ActiveRecord::RecordNotFound unless member

          render_data ::DriverApp::Respond.call(jwt: current_driver_jwt, member:, action:), DriverMembershipBlueprint
        end
      end
    end
  end
end
