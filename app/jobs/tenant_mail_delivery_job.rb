# Delivers a mailer's deliver_later in the company (tenant) and time zone it was queued in, so company records passed to
# the mailer load (acts_as_tenant requires a tenant) and times read as the company's.
class TenantMailDeliveryJob < ActionMailer::MailDeliveryJob
  def serialize = super.merge("company_id" => @company_id || ActsAsTenant.current_tenant&.id)

  def deserialize(data)
    super
    @company_id = data["company_id"]
  end

  # Wraps perform_now, not perform: the record arguments are loaded before perform runs.
  def perform_now
    company = @company_id && Company.find_by(id: @company_id)
    return super unless company

    ActsAsTenant.with_tenant(company) { Time.use_zone(company.timezone) { super } }
  end
end
