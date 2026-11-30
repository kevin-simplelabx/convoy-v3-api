# Staff Access: the email to a client's contact at a work email domain, with the single-use link to the confirmation page
# (DomainConfirmationsController). Delivered in the background through SendGrid (logged only without it).
class StaffAccessMailer < ApplicationMailer
  def confirm(row, token)
    @company = row.company.name
    @domain = row.domain
    @contact = row.contact_name
    @url = StaffAccess.confirm_url(token)
    @days = ClientEmailDomain::LINK_TTL.in_days.to_i
    mail to: row.contact_email, subject: "Confirm @#{@domain} for #{@company} in the Convoy App"
  end
end
