# Trip form drafts (V5-F3): private to the user who started them, so the scope is the user's own drafts. Whoever may create
# trips may keep drafts (a Convoy Admin reads only, and has none).
class TripDraftPolicy < ApplicationPolicy
  def index? = write?

  class Scope < ApplicationPolicy::Scope
    def resolve = scope.where(user_id: user.id)
  end
end
