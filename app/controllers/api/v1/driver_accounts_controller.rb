# Convoy Admin > Sign-ups > Drivers (V5-A4): every Convoy Driver account on the platform, who they are connected to, and
# Edit details / Suspend / Lift Suspension / Delete account. Convoy Admin only.
#   GET    /api/v1/driver_accounts?q=&page=   newest sign-up first; q = name, mobile, email or connected company name
#          → { data: [account], meta: { page, limit, count, pages, counts: { drivers, companies } } } (counts = tab labels, unfiltered)
#   GET    /api/v1/driver_accounts/:id
#   PATCH  /api/v1/driver_accounts/:id         { name, phone, email, country }
#   POST   /api/v1/driver_accounts/:id/suspend { reason }   (signs the driver out everywhere)
#   POST   /api/v1/driver_accounts/:id/lift
#   DELETE /api/v1/driver_accounts/:id         removed at once → 204
module Api
  module V1
    class DriverAccountsController < BaseController
      skip_before_action :assign_tenant

      STATUS = { "active" => "active", "pending" => "pending", "past" => "ended" }.freeze

      def index
        authorize :platform, :index?
        pagy, accounts = pagy(DriverAccount.search(params[:q]).includes(:suspended_by).order(created_at: :desc, id: :desc))
        render json: {
          data: PlatformDriverAccountBlueprint.render_as_hash(accounts, connections: connections(accounts.map(&:id))),
          meta: { page: pagy.page, limit: pagy.limit, count: pagy.count, pages: pagy.pages,
                  counts: { drivers: DriverAccount.count, companies: Company.count } }
        }
      end

      def show
        authorize :platform, :show?
        render_account account
      end

      def update
        authorize :platform, :update?
        render_account DriverAccounts::UpdateDetails.call(account:, params: params.expect(driver_account: %i[name phone email country]))
      end

      def suspend
        authorize :platform, :update?
        render_account DriverAccounts::Suspend.call(account:, by: current_user, reason: params[:reason])
      end

      def lift
        authorize :platform, :update?
        render_account DriverAccounts::Suspend.call(account:, by: current_user, lift: true)
      end

      def destroy
        authorize :platform, :destroy?
        DriverAccounts::Delete.call(account:)
        head :no_content
      end

      private

      def account = @account ||= DriverAccount.find(params[:id])

      def render_account(record)
        render json: { data: PlatformDriverAccountBlueprint.render_as_hash(record, connections: connections([ record.id ])) }
      end

      # Every company record of these accounts that is a connection (not declined or deleted), in two queries.
      def connections(ids)
        ActsAsTenant.without_tenant do
          rows = Driver.kept.where(driver_account_id: ids, status: STATUS.keys).includes(:company).to_a +
                 OperatorDriver.kept.where(driver_account_id: ids, status: STATUS.keys).includes(:company, :operator).to_a
          rows.group_by(&:driver_account_id).transform_values do |members|
            members.sort_by { [ STATUS.keys.index(it.status), it.company.name ] }.map { connection(it) }
          end
        end
      end

      def connection(member)
        since = case member.status
        when "active" then member.joined_at || member.created_at
        when "pending" then member.invited_at || member.created_at
        else member.left_at || member.updated_at
        end
        { key: DriverMembership.key(member), company: { id: member.company_id, name: member.company.name },
          operator: member.try(:operator)&.name, status: STATUS[member.status], since: }
      end
    end
  end
end
