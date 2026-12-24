# An End Customer row (a clients row with main_contractor_id, V7-R2). client_id = the main contractor; managed = it is
# also a Managed Client (Add as Client done), so it can be billed.
class ClientEndCustomerBlueprint < ApplicationBlueprint
  field(:client_id) { |c| c.main_contractor_id }
  fields :name, :managed, :created_at
end
