# A Convoy App Request Access ask as the transport company sees it.
class AccessRequestBlueprint < ApplicationBlueprint
  fields :name, :email, :domain, :company_name, :message, :created_at

  field(:client) { |r| r.client && { id: r.client_id, name: r.client.name } }
end
