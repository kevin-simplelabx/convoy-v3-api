# Templates are built from mail_designs/ (bin/rails mail:build); each mailer sets one instance variable per design field.
class ApplicationMailer < ActionMailer::Base
  default from: ENV.fetch("MAIL_FROM", "Convoy <no-reply@convoy.sg>")
  layout "mailer"
  self.delivery_job = TenantMailDeliveryJob

  helper do
    # Absolute URL of a design image (public/mail, copied there by bin/rails mail:build).
    def mail_image_url(name)
      ActionDispatch::Http::URL.full_url_for(ActionMailer::Base.default_url_options.merge(path: "/mail/#{name}"))
    end
  end

  private

  # mail with the subject of the design (<action>_subject.text.erb, built from subject.txt). Business emails (E9–E15)
  # pass the transport company: sent as "SimpleDrive via Convoy" from the Convoy address, replies to its ops email.
  # template: another action's design (the same email sent from two places).
  def designed_mail(to:, company: nil, template: action_name)
    subject = render_to_string(template: "#{mailer_name}/#{template}_subject", formats: [ :text ], layout: false)
    headers = { to:, subject: subject.squish }
    if company
      headers[:from] = email_address_with_name(Mail::Address.new(self.class.default[:from]).address, "#{company.name} via Convoy")
      headers[:reply_to] = company.ops_email if company.ops_email.present?
    end
    mail(**headers, template_name: template)
  end
end
