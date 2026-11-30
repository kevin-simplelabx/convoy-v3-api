# Managed Clients › a client › Staff Access (company clients, Corporate Shuttle on): the work email domains whose staff see
# the client's shuttles in the Convoy App, Add Domain (Send Confirmation), Resend and Remove. Rows live in a platform table
# (Convoy Admin approves them), so they are filtered by this company here.
module Api
  module V1
    class ClientEmailDomainsController < BaseController
      before_action :set_client

      # GET /clients/:client_id/email_domains → rows (newest first) + meta { available, reason }
      def index
        authorize ClientEmailDomain
        rows = domains.includes(:sent_by).order(sent_at: :desc, id: :desc).to_a
        render_list rows, ClientEmailDomainBlueprint, meta: availability
      end

      # POST /clients/:client_id/email_domains { email_domain: { domain, contact_name, contact_email } } → 201
      def create
        authorize ClientEmailDomain
        row, token = StaffAccess::Add.call(client: @client, params: params.expect(email_domain: %i[domain contact_name contact_email]), actor: current_user)
        render json: { data: ClientEmailDomainBlueprint.render_as_hash(row), **StaffAccess.dev_link(token) }, status: :created
      end

      # POST /clients/:client_id/email_domains/:id/resend
      def resend
        row, token = StaffAccess::Resend.call(row: authorize(domains.find(params[:id])))
        render json: { data: ClientEmailDomainBlueprint.render_as_hash(row), **StaffAccess.dev_link(token) }
      end

      def destroy
        StaffAccess::Remove.call(row: authorize(domains.find(params[:id])))
        head :no_content
      end

      private

      def set_client
        @client = policy_scope(Client).kept.find(params[:client_id])
      end

      def domains = ClientEmailDomain.where(company_id: current_company.id, client_id: @client.id)

      # Whether the card shows at all (the FE also reads company.addons.corporate_shuttle and the client kind).
      def availability
        reason = if !current_company.corporate_shuttle_enabled? then "corporate_shuttle_off"
        elsif !@client.company? then "not_company_client"
        end
        { available: reason.nil?, reason: }
      end
    end
  end
end
