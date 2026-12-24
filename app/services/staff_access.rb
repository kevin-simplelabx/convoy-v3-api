# Staff Access (Managed Clients card + Convoy Admin Staff Access Requests): which work email domains see a client's
# shuttles in the Convoy App. Rows: ClientEmailDomain. Three gates until clients have their own Convoy account: Convoy
# switches Corporate Shuttle on, the client's contact confirms from an address at the domain, Convoy Admin approves.
module StaffAccess
  module_function

  # The confirmation page the email links to (rendered by the API: DomainConfirmationsController).
  def confirm_url(token)
    Rails.application.routes.url_helpers.domain_confirmation_url(token, **ActionMailer::Base.default_url_options)
  end

  # The link is also returned as dev_confirm_url on dev / staging (STAFF_ACCESS_SHOW_LINK=1; staging mail only reaches
  # MAIL_ONLY_TO, so a tester cannot open the email of a client contact). Never set it in production.
  def dev_link(token) = ENV["STAFF_ACCESS_SHOW_LINK"] == "1" && token ? { dev_confirm_url: confirm_url(token) } : {}

  # The client card is for company clients of a company with the Corporate Shuttle add-on.
  def check_allowed!(client)
    raise ApplicationService::Error.new("Corporate Shuttle is not switched on for your company, so Staff Access is not available. Ask Convoy to switch it on", code: "not_enabled") unless client.company.corporate_shuttle_enabled?
    raise ApplicationService::Error.new("#{client.name} is not a company client. Staff Access is only for company clients", code: "not_company_client") unless client.company?
  end

  # Live rows of other transport companies for the same domains: { domain => [[row_id, company name]] } ("Also Live for").
  def live_elsewhere(rows)
    domains = rows.map(&:domain).uniq
    return {} if domains.empty?

    ClientEmailDomain.live.where(domain: domains).joins(:company).pluck(:domain, :id, :company_id, "companies.name")
                     .group_by(&:first).transform_values { |l| l.map { |_, id, company_id, name| [ id, company_id, name ] } }
  end
end
