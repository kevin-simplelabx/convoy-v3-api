class ClientContactBlueprint < ApplicationBlueprint
  fields :client_id, :client_end_customer_id, :name, :role, :phone, :email, :created_at
  field(:phone_display) { |c| c.phone_display }
end
