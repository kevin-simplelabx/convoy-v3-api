# A main contractor's End Customers (nested under /clients/:client_id). V7-R2: each one is a clients row with
# main_contractor_id (managed false until Add as Client); rows keep the old shape, client_id = the main contractor.
module Api
  module V1
    class ClientEndCustomersController < BaseController
      before_action :set_client

      def index
        authorize @client, :show?
        render_list @client.end_customers.order(:name), ClientEndCustomerBlueprint
      end

      def create
        authorize @client, :update?
        record = @client.end_customers.new(record_params.merge(company_id: @client.company_id, managed: false))
        record.save!
        render_data record, ClientEndCustomerBlueprint, status: :created
      end

      def update
        authorize @client, :update?
        record = find_end_customer
        record.update!(record_params)
        render_data record, ClientEndCustomerBlueprint
      end

      def destroy
        authorize @client, :update?
        EndCustomers::Remove.call(end_customer: find_end_customer)
        head :no_content
      end

      # POST /clients/:client_id/end_customers/:id/add_as_client — the row returned may be the Managed Client it merged into.
      def add_as_client
        authorize @client, :add_as_client?
        render_data EndCustomers::AddAsClient.call(end_customer: find_end_customer), ClientEndCustomerBlueprint
      end

      private

      def set_client
        @client = policy_scope(Client).kept.find(params[:client_id])
      end

      def find_end_customer = @client.end_customers.find(params[:id])

      def record_params = params.expect(client_end_customer: %i[name])
    end
  end
end
