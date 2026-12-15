# Convoy OS WebSocket (V4-C3, WorkspaceChannel): who is in the Scheduler / Plan, trips held while someone drags them, and
# "saved" signals after a write. One stream per company and page: ws:<company_id>:<page>. Everything that goes out is built
# here or in the channel from the signed-in user, never from what the browser says about itself.
module Workspace
  PAGES = %w[scheduler plan].freeze
  COLORS = %w[#7C3AED #E8590C #0B7285 #C2255C #2F9E44 #1C7ED6 #B08900 #5F3DC4].freeze
  KEY = /\A[\w|:.-]{1,100}\z/ # a run key (t12|2026-12-15|0|1|1) or a Plan item key

  # A move or time change on a trip someone else is dragging (409 held).
  class Held < StandardError
    attr_reader :by

    def initialize(by)
      @by = by
      super("#{by} is moving this trip")
    end
  end

  module_function

  def stream(company_id, page) = "ws:#{company_id}:#{page}"

  # One colour per person, the same in every tab.
  def color(user_id) = COLORS[user_id.to_i % COLORS.size]

  # Hold scope of a page: the Scheduler holds trips of the day grid; each Plan draft has its own.
  def scope(page, draft_id = nil) = page.to_s == "plan" ? "plan:#{draft_id}" : "scheduler"

  # Raises Held when another user holds one of the keys.
  def ensure_free!(company_id:, scope:, keys:, user:)
    Array(keys).each do |key|
      holder = Holds.holder(company_id, scope, key)
      raise Held, User.where(id: holder).pick(:name) || "Someone" if holder && holder != user.id
    end
  end

  # Who changed a record last ({ by:, at: }), from its audits (and its child parts'); nil when it was not a person (Sync).
  def last_change(record)
    return unless record.respond_to?(:id) && record.class.respond_to?(:base_class)

    type = record.class.base_class.name
    audits = Audited::Audit.where(user_type: "User").where(auditable_type: type, auditable_id: record.id)
                           .or(Audited::Audit.where(user_type: "User").where(associated_type: type, associated_id: record.id))
    audit = audits.order(:id).last
    name = audit && User.where(id: audit.user_id).pick(:name)
    { by: name, at: audit.created_at } if name
  end
end
