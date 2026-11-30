# Convoy Admin › Schools to Check row: the name (spelling typed most), "Also typed as", "N parents added it", "Last added",
# decision + listed school, "Looks like" (To Check rows only; pass looks_like: SchoolChecks::LooksLike.new), note,
# Updated by, and every ask (Added By) newest first. Load with includes(:directory_school, :decided_by, asks: :app_account).
class SchoolCheckBlueprint < ApplicationBlueprint
  fields :key, :name, :status, :asks_count, :last_asked_at, :note, :decided_at

  field(:status_label) { |c| SchoolCheck::STATUS_LABELS[c.status] }
  field(:also_typed_as) { |c| c.asks.map(&:name).uniq - [ c.name ] }
  field(:listed_school) { |c| c.directory_school && { id: c.directory_school_id, name: c.directory_school.name, listed: c.directory_school.kept? } }
  field(:looks_like) { |c, o| o[:looks_like]&.for(c.name) if c.to_check? }
  field(:updated_by) { |c| c.decided_by&.name || ("Convoy" if c.decided_at) }
  field(:asks) do |c|
    c.asks.map { { id: it.id, name: it.name, by: it.by_name, source: it.source, added_at: it.created_at } }
  end
end
