# Scheduler / Plan controllers: every successful write (not GET) tells the other screens of the company on that page to
# refetch (Realtime.workspace_saved, sent after the commit). `saved_keys` = the runs / items it touched (set @saved_keys).
#   announces_saves :scheduler       announces_saves :plan (the draft is @draft)       announces_saves :scheduler, only: :apply
module WorkspaceWrites
  extend ActiveSupport::Concern

  class_methods do
    def announces_saves(page, **only)
      after_action(unless: -> { request.get? || request.head? || !response.successful? }, **only) { announce_saved(page) }
    end
  end

  private

  def announce_saved(page)
    Realtime.workspace_saved(company_id: current_company&.id, page: page.to_s, user: current_user, keys: Array(@saved_keys), draft_id: (@draft&.id if page.to_s == "plan"))
  end

  # 409 held when another user is dragging one of these keys (a run key; a Plan item key with the draft).
  def ensure_not_held!(keys, page: :scheduler, draft_id: nil)
    Workspace.ensure_free!(company_id: current_company.id, scope: Workspace.scope(page, draft_id), keys:, user: current_user)
  end
end
