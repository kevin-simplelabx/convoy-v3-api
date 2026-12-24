# A client's contacts (nested under /clients/:client_id): the Contacts card of a Managed Client and the trip form pickers.
# end_customer_id filters: a customer's id, or "none" for the client's own people. Delete keeps the row for history.
module Api
  module V1
    class ClientContactsController < BaseController
      before_action :set_client

      def index
        authorize ClientContact
        render_list @client.contacts.of_customer(params[:end_customer_id]), ClientContactBlueprint
      end

      def create
        contact = authorize @client.contacts.new(contact_params)
        contact.save!
        render_data contact, ClientContactBlueprint, status: :created
      end

      def update
        contact = authorize @client.contacts.find(params[:id])
        contact.update!(contact_params)
        render_data contact, ClientContactBlueprint
      end

      def destroy
        authorize(@client.contacts.find(params[:id])).discard!
        head :no_content
      end

      private

      def set_client
        @client = policy_scope(Client).kept.find(params[:client_id])
      end

      def contact_params = params.expect(client_contact: %i[name role phone email client_end_customer_id])
    end
  end
end
