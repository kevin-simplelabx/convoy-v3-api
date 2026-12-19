# Convoy Admin > Sign-ups > Drivers: one Convoy Driver account with its region, status and company connections. Pass
# connections: { account_id => [connection] } (DriverAccountsController#connections).
class PlatformDriverAccountBlueprint < Blueprinter::Base
  identifier :id
  fields :name, :preferred_name, :phone, :phone_display, :email, :country, :last_sign_in_at

  field(:region) { |a| Country.lookup(a.country)&.then { { code: it.code, name: it.name } } }
  field(:signed_up_at) { |a| a.created_at }
  field(:status) { |a| a.suspended? ? "suspended" : "active" }
  field(:suspension) do |a|
    a.suspended? ? { reason: a.suspended_reason, at: a.suspended_at, by: a.suspended_by&.name } : nil
  end
  # The day the account goes after Delete Account in the app (null when none is scheduled).
  field(:deletion_on) { |a| a.deletion_on }
  # [{ key, company { id, name }, operator, status active | pending | ended, since }]: Active, Pending, Ended, then by company.
  field(:connections) { |a, o| o.dig(:connections, a.id) || [] }
  # "N companies": every connection not ended.
  field(:connected_count) { |a, o| (o.dig(:connections, a.id) || []).count { it[:status] != "ended" } }
end
