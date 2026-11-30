# Convoy Admin › Transport Companies › Staff Access Requests: every domain a transport company asked for (waiting for
# Convoy first, then the newest), Approve (→ Live) / Decline on rows the client's contact confirmed. meta.waiting = the
# card's "Waiting: N".
module Api
  module V1
    class StaffAccessRequestsController < BaseController
      skip_before_action :assign_tenant
      # Rows of every company, with their clients (company data): read outside any tenant.
      around_action { |_, action| ActsAsTenant.without_tenant(&action) }

      # GET /staff_access_requests?status=confirmed|sent|live|declined
      def index
        authorize :platform, :index?
        scope = ClientEmailDomain.admin_order.includes(:company, :client, :sent_by)
        scope = scope.where(status: params[:status]) if ClientEmailDomain.statuses.key?(params[:status])
        pagy, rows = pagy(scope)
        render json: {
          data: ClientEmailDomainBlueprint.render_as_hash(rows, view: :admin, also_live: StaffAccess.live_elsewhere(rows)),
          meta: { page: pagy.page, limit: pagy.limit, count: pagy.count, pages: pagy.pages, waiting: ClientEmailDomain.confirmed.count,
                  statuses: ClientEmailDomain::STATUS_LABELS }
        }
      end

      def approve = decide(true)
      def decline = decide(false)

      private

      def decide(approve)
        authorize :platform, :update?
        row = StaffAccess::Decide.call(row: ClientEmailDomain.find(params[:id]), approve:, actor: current_user)
        render json: { data: ClientEmailDomainBlueprint.render_as_hash(row, view: :admin, also_live: StaffAccess.live_elsewhere([ row ])) }
      end
    end
  end
end
