# Convoy OS: people in the Scheduler and Plan of one company (V4-C3). Subscribe with { channel: "WorkspaceChannel", page: "scheduler" | "plan" }.
# The company is the signed-in user's (a Convoy Admin: the company picked for the sign-in), never a parameter.
#
# The browser performs (all data is cleaned here; name, colour and user come from the sign-in):
#   presence { date, view, layout, editing, dragging_key, scroll: { x, y }, plan: { draft_id, date } }  every few seconds and on change
#   bye                                                                                                 leaving the page
#   hold { key, draft_id }   a drag started (send again every few seconds while it lasts) · release { key, draft_id }  dropped or cancelled
# The server sends (to everyone on the page; `tab` is the sender's connection, so two tabs of one person are two entries):
#   ready { tab, user, can_hold }       to the new subscriber · sync   everyone sends presence (and holds) again
#   presence { tab, user_id, name, color, role, … } · bye { tab } · hold { tab, key, draft_id, by } · release { tab, key, draft_id }
#   hold_denied { key, draft_id, by }   to the one who asked, when somebody else holds the key
#   saved { page, keys, draft_id, by }  after a Scheduler / Plan write was committed (Realtime.workspace_saved): refetch
# A Convoy Admin watches and shows in the list, but never holds (hold is ignored). Live drag positions and pointers are not sent.
class WorkspaceChannel < ApplicationCable::Channel
  CHECK = 1.minute
  PRESENCE_GAP = 0.5.seconds
  MAX_HOLDS = 20

  periodically :check_access, every: CHECK

  def subscribed
    @page = params[:page].to_s
    @user = connection.try(:user_jwt)&.user
    @company_id = current_company_id
    return reject unless @user && @company_id && Workspace::PAGES.include?(@page)

    @tab = SecureRandom.hex(4)
    @holds = Set.new
    stream_from Workspace.stream(@company_id, @page)
    transmit({ type: "ready", tab: @tab, user: identity, can_hold: can_hold? })
    send_all(type: "sync")
  end

  def unsubscribed
    return unless @holds

    @holds.each { |scope, key, draft_id| let_go(scope, key, draft_id) }
    send_all(type: "bye", tab: @tab)
  end

  def presence(data)
    return if @last_presence && Time.current - @last_presence < PRESENCE_GAP

    @last_presence = Time.current
    send_all(type: "presence", tab: @tab, page: @page, **identity, **clean(data))
  end

  def bye(_data = nil)
    send_all(type: "bye", tab: @tab)
  end

  def hold(data)
    return unless can_hold?

    scope, key, draft_id = target(data)
    return unless scope
    return if @holds.size >= MAX_HOLDS && !@holds.include?([ scope, key, draft_id ])

    holder = Workspace::Holds.take(@company_id, scope, key, @user.id)
    if holder == @user.id
      @holds << [ scope, key, draft_id ]
      send_all(type: "hold", tab: @tab, key:, draft_id:, by: identity)
    else
      transmit({ type: "hold_denied", key:, draft_id:, by: { name: User.where(id: holder).pick(:name) || "Someone" } })
    end
  end

  def release(data)
    scope, key, draft_id = target(data)
    return unless scope && @holds.delete?([ scope, key, draft_id ])

    let_go(scope, key, draft_id)
  end

  private

  def can_hold? = !@user.convoy_admin?

  def identity = { user_id: @user.id, name: @user.shown_name, color: Workspace.color(@user.id), role: @user.role }

  def send_all(payload) = ActionCable.server.broadcast(Workspace.stream(@company_id, @page), payload)

  def let_go(scope, key, draft_id)
    Workspace::Holds.release(@company_id, scope, key, @user.id)
    send_all(type: "release", tab: @tab, key:, draft_id:)
  end

  # The company this sign-in works in now.
  def current_company_id
    return unless @user
    return @user.company_id unless @user.convoy_admin?

    AllowlistedJwt.where(id: connection.try(:user_jwt).id).pick(:company_id)
  end

  # [scope, key, draft_id] of a hold message, or nil (bad key, or a draft that is not this company's).
  def target(data)
    key = data["key"].to_s
    return unless key.match?(Workspace::KEY)
    return [ Workspace.scope(@page), key, nil ] if @page == "scheduler"

    draft_id = data["draft_id"].to_i
    return unless draft_id.positive? && ActsAsTenant.without_tenant { FleetPlanDraft.exists?(id: draft_id, company_id: @company_id) }

    [ Workspace.scope(@page, draft_id), key, draft_id ]
  end

  # What the browser may say about itself: short strings, a date, numbers.
  def clean(data)
    plan = sub_hash(data["plan"])
    scroll = sub_hash(data["scroll"])
    {
      date: date(data["date"]), view: short(data["view"]), layout: short(data["layout"]), editing: data["editing"] == true,
      dragging_key: (data["dragging_key"].to_s if data["dragging_key"].to_s.match?(Workspace::KEY)),
      scroll: { x: scroll["x"].to_i.clamp(0, 1_000_000), y: scroll["y"].to_i.clamp(0, 1_000_000) },
      plan: { draft_id: plan["draft_id"].presence&.to_i, date: date(plan["date"]) }
    }
  end

  def sub_hash(value) = value.is_a?(Hash) ? value.with_indifferent_access : {}

  def short(value) = value.to_s.first(20).presence

  def date(value)
    Date.iso8601(value.to_s).iso8601
  rescue Date::Error
    nil
  end

  # Closes the socket when the sign-in ended, the user was turned off, or the company is no longer the one subscribed to.
  def check_access
    return if signed_in? && current_company_id == @company_id

    connection.close(reason: ActionCable::INTERNAL[:disconnect_reasons][:unauthorized], reconnect: false)
  end
end
