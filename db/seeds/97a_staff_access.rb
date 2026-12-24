# Staff Access (Managed Clients card + Convoy Admin Staff Access Requests), one row per state:
#   SimpleDrive · Google Asia Pacific · google.com      Live (approved by "Convoy (seed)"): rachel.tan@google.com is invited (99c)
#   SimpleDrive · DBS Bank · dbs.com                     confirmed by Daniel Ng: waiting for Convoy (Approve / Decline)
#   SimpleDrive · DBS Bank · dbs.com.sg                  declined by the client ("Client said this is not right")
#   SimpleDrive · Marina Bay Sands · marinabaysands.com  sent, waiting for the client (Resend; staging shows dev_confirm_url)
#   Island Coaches · Google Asia Pacific · google.com    confirmed: Convoy Admin sees "Also Live for SimpleDrive"
# Before 99c_app_links, which matches work emails to Live domains.
def staff_access(code, client_name, domain, contact_name, contact_email, status, sent:, **attrs)
  company = Company.find_by(code:) or return
  ActsAsTenant.with_tenant(company) do
    client = Client.kept.managed.find_or_initialize_by(name: client_name)
    client.update!(kind: :company) if client.new_record?
    row = ClientEmailDomain.find_or_initialize_by(company_id: company.id, client_id: client.id, domain:)
    row.issue_link if row.token_digest.nil?
    row.update!(contact_name:, contact_email:, status:, sent_at: sent, sent_by: User.kept.find_by(company:, owner: true), **attrs)
  end
end

today = Time.current.beginning_of_day
staff_access("SD", "Google Asia Pacific", "google.com", "Grace Lim", "grace.lim@google.com", "live", sent: today - 28.days,
             confirmed_at: today - 27.days, decided_at: today - 27.days, decided_by_name: "Convoy (seed)")
staff_access("SD", "DBS Bank", "dbs.com", "Daniel Ng", "daniel.ng@dbs.com", "confirmed", sent: today - 3.days, confirmed_at: today - 2.days)
staff_access("SD", "DBS Bank", "dbs.com.sg", "Daniel Ng", "daniel.ng@dbs.com.sg", "declined", sent: today - 10.days,
             decided_at: today - 9.days, decided_by_name: "Daniel Ng", reason: ClientEmailDomain::DECLINED_BY_CLIENT)
staff_access("SD", "Marina Bay Sands", "marinabaysands.com", "Rebecca Chua", "rebecca.chua@marinabaysands.com", "sent", sent: today - 1.day)
staff_access("ICS", "Google Asia Pacific", "google.com", "Grace Lim", "grace.lim@google.com", "confirmed", sent: today - 2.days,
             confirmed_at: today - 1.day)
