# A Staff Access domain: the client card row (default) and the Convoy Admin Staff Access Requests row (:admin, pass
# also_live: StaffAccess.live_elsewhere(rows)). decided_* = who approved or declined (declined by the client's contact:
# decided_by = their name, reason "Client said this is not right").
class ClientEmailDomainBlueprint < ApplicationBlueprint
  fields :client_id, :domain, :status, :status_label, :contact_name, :contact_email, :sent_at, :confirmed_at, :decided_at, :reason

  field(:sent_by) { |r| r.sent_by&.name }
  field(:decided_by) { |r| r.decided_by_name }
  field(:can_resend) { |r| r.sent? }

  view :admin do
    field(:company) { |r| { id: r.company_id, name: r.company.name } }
    field(:client) { |r| { id: r.client_id, name: r.client.name } }
    field(:can_decide) { |r| r.confirmed? }
    # Other transport companies with the same domain Live: "Also Live for <names> (staff see both, each labelled)".
    field(:also_live_for) do |r, options|
      options[:also_live].fetch(r.domain, []).filter_map { |_id, company_id, name| name if company_id != r.company_id }
    end
  end
end
