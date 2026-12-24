# New Booking › Service For › Add New Customer (clients that are main contractors): their own customer, kept on the
# client for next time (the same name, any case, is not added twice).
module Api
  module V1
    module Portal
      class EndCustomersController < AppController
        # POST /portal/end_customers { name }
        def create
          authorize_portal Booking, :create?
          raise ApplicationService::Error.new("Service For is only for main contractors, and #{current_client.name} is not one. Book the trip for your own company", code: "not_main_contractor") unless current_client.main_contractor?

          name = params.require(:name).to_s.squish
          raise ApplicationService::Error.new("Enter the customer's name, so the trip shows who it is for", field_code: "required", field: :name) if name.blank?

          # V7-R2: a clients row on the main contractor's End Customer list (not a Managed Client).
          customer = current_client.end_customers.find_by("lower(name) = ?", name.downcase) ||
                     current_client.end_customers.create!(company_id: current_client.company_id, name:, managed: false)
          render json: { data: { id: customer.id, name: customer.name } }, status: :created
        end
      end
    end
  end
end
