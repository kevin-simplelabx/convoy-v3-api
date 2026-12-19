# A Live Ops view (V5-D1): `mine` = the signed-in user made it; `can_edit` = they may edit / delete it (anyone who can see it,
# not a Convoy Admin: Q10b). Pass `user:` when rendering.
class LiveViewBlueprint < ApplicationBlueprint
  fields :name, :client_id, :share, :lock_version, :created_at, :updated_at
  field(:client) { |v| { id: v.client.id, name: v.client.name, archived: v.client.discarded? } }
  field(:created_by) { |v| v.created_by&.slice(:id, :name) }
  field(:mine) { |v, o| v.created_by_id.present? && v.created_by_id == o[:user]&.id }
  field(:can_edit) { |v, o| o[:user].present? && Pundit.policy!(o[:user], v).update? }
end
