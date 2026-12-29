# Route changes (V9-R3) follow Edit Trip: every company user; a Convoy Admin reads only.
class RouteChangePolicy < ApplicationPolicy
  def tell? = write?
  def told? = write?
end
