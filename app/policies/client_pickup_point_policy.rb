class ClientPickupPointPolicy < ClientPolicy
  # Not Client rows: ClientPolicy::Scope (managed clients) does not apply.
  class Scope < ApplicationPolicy::Scope; end
end
