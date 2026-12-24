# Managed Clients: any company user may add one (Add New Client in the trip form) and edit its sites and points.
# V7-R2: the scope is Managed Clients only; End Customer rows (managed false) are reached through their main contractor
# (/clients/:id/end_customers). Add as Client follows create?.
class ClientPolicy < ApplicationPolicy
  def add_as_client? = create?

  class Scope < ApplicationPolicy::Scope
    def resolve = scope.managed
  end
end
